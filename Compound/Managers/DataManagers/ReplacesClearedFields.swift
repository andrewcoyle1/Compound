//
//  ReplacesClearedFields.swift
//  Compound
//
//  The save path every sync engine's Firestore writes go through. `SwiftfulDataManagers+Alias`
//  points `FirebaseRemoteCollectionService` and `FirebaseRemoteDocumentService` at the two
//  services below, so `Dependencies` builds these without naming them.
//

@preconcurrency import FirebaseFirestore
import SwiftfulDataManagers
import SwiftfulDataManagersFirebase

/// A model whose save writes exactly what it holds: a field it leaves out (nil) is deleted, and a
/// map is replaced whole.
///
/// The package saves with `setData(from:merge: true)`. A merge skips a nil field and merges a
/// nested map key by key, so a cleared note, end date or nutrient never reached Firestore and came
/// back on the next sync, and a goal whose objective changed kept both objective keys and stopped
/// decoding. A conforming model's save lists each of its `CodingKeys` as a merge field instead.
/// Fields it does not declare, such as one only another client writes, are still left alone.
///
/// A declared field somebody else writes too (likes, counts, a moderation flag, a field stamped on
/// its own later) has to be named in `fieldsKeptWhenNil` or `listsOthersWrite`, or this device's copy,
/// read before theirs arrived, would delete or replace what they wrote. So does one that decodes to
/// nil when this build cannot read its value. A profile, created at sign-in from partial data, should
/// not adopt this at all.
protocol ReplacesClearedFields {
    associatedtype CodingKeys: CodingKey & CaseIterable & Hashable

    /// Left as stored when nil here, rather than deleted.
    static var fieldsKeptWhenNil: Set<CodingKeys> { get }

    /// Lists a save never changes: it makes an empty one where there is none, since the model needs
    /// the field to decode, and otherwise leaves the stored one alone.
    static var listsOthersWrite: Set<CodingKeys> { get }
}

extension ReplacesClearedFields {
    static var fieldsKeptWhenNil: Set<CodingKeys> { [] }
    static var listsOthersWrite: Set<CodingKeys> { [] }
}

enum FirestoreFieldWrite {

    struct Replacement {
        var data: [String: Any]
        var untouchedLists: Set<String> = []
        var mergeFields: [String] { Array(data.keys) }
    }

    /// Narrows the save made inside `withValue` to these fields: see `FieldChanges`. Task-local
    /// because the save reaches the services here through the package's sync engines, which pass on
    /// the model alone.
    @TaskLocal static var changes: FieldChanges?

    /// What an update made inside `withValue` does to these lists, by field. The engine is still handed
    /// the resulting list, for the mocks, but Firestore is sent only the change: a queued write of the
    /// whole list would drop whatever the server or another device added before it arrived.
    @TaskLocal static var listChanges: [String: ListChange] = [:]

    enum ListChange: Equatable {
        case adding(String), removing(String)
    }

    /// The data and merge fields for saving `model`, or nil when it keeps the package's merge.
    /// `stored` is asked only when the answer matters: a narrowed save whose document has not loaded.
    @MainActor
    static func replacing<T: Encodable>(
        _ model: T,
        stored: () async -> StoredDocument = { .present }
    ) async throws -> Replacement? {
        if let changes, try await isNarrowed(changes, stored: stored) {
            let encoded = try Firestore.Encoder().encode(model)
            return Replacement(data: Dictionary(uniqueKeysWithValues: changes.fields.map { ($0, encoded[$0] ?? FieldValue.delete()) }))
        }
        guard let owned = model as? any ReplacesClearedFields else { return nil }
        return replacement(for: owned, data: try Firestore.Encoder().encode(model))
    }

    @MainActor
    private static func isNarrowed(_ changes: FieldChanges, stored: () async -> StoredDocument) async throws -> Bool {
        guard !changes.isLoaded, !changes.canStandAlone else { return true }
        switch await stored() {
        case .present: return true
        // Every client needs the required fields to read a new document, so it is written whole.
        case .missing: return false
        case .unknown: throw NotLoadedError()
        }
    }

    private static func replacement<M: ReplacesClearedFields>(for _: M, data encoded: [String: Any]) -> Replacement {
        var data = encoded
        for key in M.CodingKeys.allCases where data[key.stringValue] == nil && !M.fieldsKeptWhenNil.contains(key) {
            data[key.stringValue] = FieldValue.delete()
        }
        for key in M.listsOthersWrite {
            data[key.stringValue] = FieldValue.arrayUnion([])
        }
        return Replacement(data: data, untouchedLists: Set(M.listsOthersWrite.map(\.stringValue)))
    }

    /// What this device knows of a document.
    enum StoredDocument {
        case present, missing, unknown
    }

    struct NotLoadedError: LocalizedError {
        var errorDescription: String? { String(localized: "Please check your internet connection and try again.") }
    }
}

/// The fields one save writes, leaving the rest of the stored document alone. For a document that is
/// edited one setting at a time: saving it whole wrote defaults over everything else whenever the
/// stored one had not loaded, or could not be read.
struct FieldChanges {
    var fields: Set<String>
    /// The stored document was read, so it exists.
    var isLoaded: Bool
    /// The fields make a readable document by themselves, so they are written without knowing
    /// whether one is stored.
    var canStandAlone: Bool
}

/// Queues Firestore writes on the device. None of them waits for the server, which offline would be
/// for ever; a write the server later refuses goes to `reportRefusal`.
@MainActor
protocol FirestoreWriting {
    func set(_ data: [String: Any], mergeFields: [String]?, path: String, id: String)
    func update(_ data: [String: Any], listChanges: [String: FirestoreFieldWrite.ListChange], path: String, id: String)
    func delete(path: String, id: String)
    /// Returns once the server has deleted it.
    func deleteOnServer(path: String, id: String) async throws
    /// From the device's own copy, or the server when the device has never read it.
    func stored(path: String, id: String) async -> FirestoreFieldWrite.StoredDocument
}

@MainActor
struct FirestoreWriter: FirestoreWriting {

    /// Set once by `Dependencies`.
    static var reportRefusal: (@MainActor (Error) -> Void)?

    fileprivate nonisolated static let reportingRefusal: @Sendable (Error?) -> Void = { error in
        guard let error else { return }
        Task { @MainActor in reportRefusal?(error) }
    }

    private func reference(_ path: String, _ id: String) -> DocumentReference {
        Firestore.firestore().collection(path).document(id)
    }

    func set(_ data: [String: Any], mergeFields: [String]?, path: String, id: String) {
        if let mergeFields {
            reference(path, id).setData(data, mergeFields: mergeFields, completion: Self.reportingRefusal)
        } else {
            reference(path, id).setData(data, merge: true, completion: Self.reportingRefusal)
        }
    }

    func update(_ data: [String: Any], listChanges: [String: FirestoreFieldWrite.ListChange], path: String, id: String) {
        let changes: [String: Any] = listChanges.mapValues { change in
            switch change {
            case .adding(let element): FieldValue.arrayUnion([element])
            case .removing(let element): FieldValue.arrayRemove([element])
            }
        }
        reference(path, id).updateData(data.merging(changes) { $1 }, completion: Self.reportingRefusal)
    }

    func delete(path: String, id: String) {
        reference(path, id).delete(completion: Self.reportingRefusal)
    }

    func deleteOnServer(path: String, id: String) async throws {
        try await reference(path, id).delete()
    }

    func stored(path: String, id: String) async -> FirestoreFieldWrite.StoredDocument {
        let reference = reference(path, id)
        if let kept = try? await reference.getDocument(source: .cache) { return kept.exists ? .present : .missing }
        guard let fetched = try? await reference.getDocument(source: .server) else { return .unknown }
        return fetched.exists ? .present : .missing
    }
}

/// Writes made straight to Firestore, for the services that go round the sync engines. They return
/// once the write is queued on the device, where Firestore's `async` forms wait for the server.
extension DocumentReference {
    func queueSet(_ data: [String: Any]) { setData(data, completion: FirestoreWriter.reportingRefusal) }
    func queueUpdate(_ fields: [String: Any]) { updateData(fields, completion: FirestoreWriter.reportingRefusal) }
    func queueDelete() { delete(completion: FirestoreWriter.reportingRefusal) }
}

extension WriteBatch {
    func queueCommit() { commit(completion: FirestoreWriter.reportingRefusal) }
}

/// The writes both services below share.
@MainActor
private struct FirestoreWrites {
    let writer: any FirestoreWriting
    let collectionPath: () -> String?

    private func path() throws -> String {
        guard let path = collectionPath() else { throw FirebaseServiceError.collectionPathNotAvailable }
        return path
    }

    func save<T: DataSyncModelProtocol>(_ model: T) async throws {
        let path = try path()
        if let write = try await FirestoreFieldWrite.replacing(model, stored: { await writer.stored(path: path, id: model.id) }) {
            writer.set(write.data, mergeFields: write.mergeFields, path: path, id: model.id)
        } else {
            writer.set(try Firestore.Encoder().encode(model), mergeFields: nil, path: path, id: model.id)
        }
    }

    func update(id: String, data: [String: any DMCodableSendable]) throws {
        let listChanges = FirestoreFieldWrite.listChanges.filter { data[$0.key] != nil }
        let values = data.filter { listChanges[$0.key] == nil }.mapValues { $0 as Any }
        writer.update(values, listChanges: listChanges, path: try path(), id: id)
    }

    func delete(id: String, waitsForServer: Bool = false) async throws {
        guard waitsForServer else { return writer.delete(path: try path(), id: id) }
        try await writer.deleteOnServer(path: try path(), id: id)
    }
}

@MainActor
final class FirestoreCollectionService<T: DataSyncModelProtocol>: RemoteCollectionService {

    private let base: SwiftfulDataManagersFirebase.FirebaseRemoteCollectionService<T>
    private let writes: FirestoreWrites

    init(collectionPath: @escaping () -> String?, writer: any FirestoreWriting = FirestoreWriter()) {
        self.base = .init(collectionPath: collectionPath)
        self.writes = FirestoreWrites(writer: writer, collectionPath: collectionPath)
    }

    func saveDocument(_ model: T) async throws { try await writes.save(model) }
    func getCollection() async throws -> [T] { try await base.getCollection() }
    func getDocument(id: String) async throws -> T { try await base.getDocument(id: id) }
    func streamDocument(id: String) -> AsyncThrowingStream<T?, Error> { base.streamDocument(id: id) }
    func updateDocument(id: String, data: [String: any DMCodableSendable]) async throws { try writes.update(id: id, data: data) }
    func streamCollection() -> AsyncThrowingStream<[T], Error> { base.streamCollection() }
    func streamCollection(query: QueryBuilder) -> AsyncThrowingStream<[T], Error> { base.streamCollection(query: query) }
    func streamCollectionUpdates() -> (updates: AsyncThrowingStream<T, Error>, deletions: AsyncThrowingStream<String, Error>) { base.streamCollectionUpdates() }
    func streamCollectionUpdates(query: QueryBuilder) -> (updates: AsyncThrowingStream<T, Error>, deletions: AsyncThrowingStream<String, Error>) { base.streamCollectionUpdates(query: query) }
    func streamCollectionChanges(query: QueryBuilder?) -> AsyncThrowingStream<CollectionChanges<T>, Error> { base.streamCollectionChanges(query: query) }
    func deleteDocument(id: String) async throws { try await writes.delete(id: id) }
    func getDocuments(query: QueryBuilder) async throws -> [T] { try await base.getDocuments(query: query) }
}

@MainActor
struct FirestoreDocumentService<T: DataSyncModelProtocol>: RemoteDocumentService {

    private let base: SwiftfulDataManagersFirebase.FirebaseRemoteDocumentService<T>
    private let writes: FirestoreWrites
    private let deletesOnServer: Bool

    /// `deletesOnServer` makes a delete wait until the server has done it: the profile's, because
    /// the account is deleted next, and a delete still queued then would never be allowed.
    init(collectionPath: @escaping () -> String?, deletesOnServer: Bool = false, writer: any FirestoreWriting = FirestoreWriter()) {
        self.base = .init(collectionPath: collectionPath)
        self.writes = FirestoreWrites(writer: writer, collectionPath: collectionPath)
        self.deletesOnServer = deletesOnServer
    }

    func saveDocument(_ model: T) async throws { try await writes.save(model) }
    func getDocument(id: String) async throws -> T { try await base.getDocument(id: id) }
    func updateDocument(id: String, data: [String: any DMCodableSendable]) async throws { try writes.update(id: id, data: data) }
    func streamDocument(id: String) -> AsyncThrowingStream<T?, Error> { base.streamDocument(id: id) }
    func deleteDocument(id: String) async throws { try await writes.delete(id: id, waitsForServer: deletesOnServer) }
}
