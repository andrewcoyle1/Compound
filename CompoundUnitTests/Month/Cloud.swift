//
//  Cloud.swift
//  CompoundUnitTests
//
//  A Firestore of its own for one made-up person, kept as JSON, so that a second phone reads what the
//  first one wrote and nothing else. Saves merge as Firestore's do (`FirestoreSaveSemantics`), and do not
//  wait. A phone that is offline keeps its writes until it is back.
//

import Foundation
import SwiftfulDataManagers
@testable import Compound

@MainActor
final class Cloud {
    private(set) var documents: [String: [String: Data]] = [:]

    func put(_ data: Data?, at id: String, in collection: String) { documents[collection, default: [:]][id] = data }

    /// Puts a document there as another device or the server would.
    func seed<T: DataSyncModelProtocol>(_ model: T, in collection: String) throws {
        put(try JSONEncoder().encode(model), at: model.id, in: collection)
    }

    /// Changes one field of every document there.
    func set(_ field: String, to value: Any, in collection: String) throws {
        for (id, data) in documents[collection] ?? [:] {
            var fields = try JSONSerialization.jsonObject(with: data) as? [String: Any] ?? [:]
            fields[field] = value
            put(try JSONSerialization.data(withJSONObject: fields), at: id, in: collection)
        }
    }
}

/// One phone's view of the cloud: what it last read, and what it has yet to send.
@MainActor
final class CloudConnection {
    private let cloud: Cloud
    private var cache: [String: [String: Data]]
    private var waiting: [(collection: String, id: String)] = []
    private(set) var unreadable: [String] = []

    var isOnline = true {
        didSet {
            guard isOnline else { return }
            for write in waiting { cloud.put(cache[write.collection]?[write.id], at: write.id, in: write.collection) }
            waiting = []
        }
    }

    var waitingCount: Int { waiting.count }

    init(_ cloud: Cloud) {
        self.cloud = cloud
        cache = cloud.documents
    }

    func all<T: DataSyncModelProtocol>(_ type: T.Type, in collection: String) -> [T] {
        (cache[collection] ?? [:]).sorted { $0.key < $1.key }.compactMap { read($0.value, as: type, name: "\(collection)/\($0.key)") }
    }

    func one<T: DataSyncModelProtocol>(_ type: T.Type, id: String, in collection: String) -> T? {
        cache[collection]?[id].flatMap { read($0, as: type, name: "\(collection)/\(id)") }
    }

    func write<T: DataSyncModelProtocol>(_ model: T?, id: String, in collection: String) throws {
        let data = try model.map { try JSONEncoder().encode($0) }
        cache[collection, default: [:]][id] = data
        if isOnline { cloud.put(data, at: id, in: collection) } else { waiting.append((collection, id)) }
    }

    /// Firestore drops a document it can't decode without a word. Here it is kept for the test to fail on.
    private func read<T: DataSyncModelProtocol>(_ data: Data, as type: T.Type, name: String) -> T? {
        do {
            return try JSONDecoder().decode(type, from: data)
        } catch {
            unreadable.append("\(name): \(error)")
            return nil
        }
    }

    // MARK: - Engines

    func collection<T: DataSyncModelProtocol>(_ name: String) -> CollectionSyncEngine<T> {
        CollectionSyncEngine(remote: CloudCollection<T>(self, name), managerKey: TestManagers.key(name), enableLocalPersistence: false)
    }

    func document<T: DataSyncModelProtocol>(_ name: String) -> DocumentSyncEngine<T> {
        DocumentSyncEngine(remote: CloudDocument<T>(self, name), managerKey: TestManagers.key(name), enableLocalPersistence: false)
    }

    enum Failure: Error { case notFound }

    static func changing<T: DataSyncModelProtocol>(_ model: T, _ fields: [String: any DMCodableSendable]) throws -> T {
        var object = try JSONSerialization.jsonObject(with: JSONEncoder().encode(model)) as? [String: Any] ?? [:]
        for (key, value) in fields {
            object[key] = try JSONSerialization.jsonObject(with: JSONEncoder().encode(value), options: .fragmentsAllowed)
        }
        return try JSONDecoder().decode(T.self, from: JSONSerialization.data(withJSONObject: object))
    }
}

@MainActor
final class CloudCollection<T: DataSyncModelProtocol>: RemoteCollectionService {
    private let cloud: CloudConnection
    private let name: String
    private var updates: AsyncThrowingStream<T, Error>.Continuation?
    private var deletions: AsyncThrowingStream<String, Error>.Continuation?

    init(_ cloud: CloudConnection, _ name: String) {
        self.cloud = cloud
        self.name = name
    }

    func getCollection() async throws -> [T] { cloud.all(T.self, in: name) }
    func getDocuments(query: QueryBuilder) async throws -> [T] { cloud.all(T.self, in: name) }

    func getDocument(id: String) async throws -> T {
        guard let found = cloud.one(T.self, id: id, in: name) else { throw CloudConnection.Failure.notFound }
        return found
    }

    func saveDocument(_ model: T) async throws {
        let saved = try await FirestoreSaveSemantics.apply(model, onto: cloud.one(T.self, id: model.id, in: name))
        try cloud.write(saved, id: saved.id, in: name)
        updates?.yield(saved)
    }

    func updateDocument(id: String, data: [String: any DMCodableSendable]) async throws {
        let changed = try CloudConnection.changing(try await getDocument(id: id), data)
        try cloud.write(changed, id: id, in: name)
        updates?.yield(changed)
    }

    func deleteDocument(id: String) async throws {
        try cloud.write(T?.none, id: id, in: name)
        deletions?.yield(id)
    }

    func streamDocument(id: String) -> AsyncThrowingStream<T?, Error> {
        AsyncThrowingStream { $0.yield(cloud.one(T.self, id: id, in: name)) }
    }

    func streamCollection() -> AsyncThrowingStream<[T], Error> { AsyncThrowingStream { $0.yield(cloud.all(T.self, in: name)) } }
    func streamCollection(query: QueryBuilder) -> AsyncThrowingStream<[T], Error> { streamCollection() }

    func streamCollectionUpdates() -> (updates: AsyncThrowingStream<T, Error>, deletions: AsyncThrowingStream<String, Error>) {
        let (updateStream, updates) = AsyncThrowingStream<T, Error>.makeStream()
        let (deletionStream, deletions) = AsyncThrowingStream<String, Error>.makeStream()
        self.updates = updates
        self.deletions = deletions
        return (updateStream, deletionStream)
    }

    func streamCollectionUpdates(query: QueryBuilder) -> (updates: AsyncThrowingStream<T, Error>, deletions: AsyncThrowingStream<String, Error>) {
        streamCollectionUpdates()
    }
}

@MainActor
final class CloudDocument<T: DataSyncModelProtocol>: RemoteDocumentService {
    private let cloud: CloudConnection
    private let name: String
    private var listener: (id: String, stream: AsyncThrowingStream<T?, Error>.Continuation)?

    init(_ cloud: CloudConnection, _ name: String) {
        self.cloud = cloud
        self.name = name
    }

    func getDocument(id: String) async throws -> T {
        guard let found = cloud.one(T.self, id: id, in: name) else { throw CloudConnection.Failure.notFound }
        return found
    }

    func saveDocument(_ model: T) async throws {
        try put(try await FirestoreSaveSemantics.apply(model, onto: cloud.one(T.self, id: model.id, in: name)), id: model.id)
    }

    func updateDocument(id: String, data: [String: any DMCodableSendable]) async throws {
        try put(try CloudConnection.changing(try await getDocument(id: id), data), id: id)
    }

    func deleteDocument(id: String) async throws { try put(nil, id: id) }

    func streamDocument(id: String) -> AsyncThrowingStream<T?, Error> {
        let (stream, continuation) = AsyncThrowingStream<T?, Error>.makeStream()
        listener = (id, continuation)
        continuation.yield(cloud.one(T.self, id: id, in: name))
        return stream
    }

    private func put(_ model: T?, id: String) throws {
        try cloud.write(model, id: id, in: name)
        if let listener, listener.id == id { listener.stream.yield(model) }
    }
}
