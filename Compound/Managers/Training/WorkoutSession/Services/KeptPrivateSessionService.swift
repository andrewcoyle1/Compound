//
//  KeptPrivateSessionService.swift
//  Compound
//
//  The user's own workouts, from the two places they are stored: `workout_sessions`, which whoever may see the
//  user's workouts can read, and `private_workouts`, which only the user can. The sync engine above it sees one list.
//

import Foundation
import SwiftfulDataManagers

/// Whether this account may keep a workout to itself yet: the server has answered for the place they go.
/// Until then no screen offers it, because a workout meant to be private is never saved where others can read it.
@Observable
@MainActor
final class KeptPrivateAvailability {
    var isReady: Bool

    init(isReady: Bool = false) { self.isReady = isReady }
}

enum KeptPrivateError: LocalizedError {
    case notReady

    var errorDescription: String? { String(localized: "This workout can't be kept to yourself yet. Try again in a moment.") }
}

@MainActor
final class KeptPrivateSessionService: RemoteCollectionService {

    /// The one save that may show friends a workout kept private. Any other leaves it where it is, so a copy
    /// made before it was kept private can't bring it back. Task-local because the save comes through the sync engine.
    @TaskLocal static var isSharing = false

    private enum Place: CaseIterable {
        case shared, kept

        var other: Place { self == .shared ? .kept : .shared }
    }

    private let shared: any RemoteCollectionService<WorkoutSessionModel>
    private let kept: any RemoteCollectionService<WorkoutSessionModel>
    private let mover: any WorkoutMoving
    private let availability: KeptPrivateAvailability
    /// When to ask for the private workouts again after their listener fails.
    private let retryDelays: [Duration]

    private var held: [Place: [String: WorkoutSessionModel]] = [:]
    private var feed: Feed?

    init(
        shared: any RemoteCollectionService<WorkoutSessionModel>,
        kept: any RemoteCollectionService<WorkoutSessionModel>,
        mover: any WorkoutMoving,
        availability: KeptPrivateAvailability,
        retryDelays: [Duration] = [.seconds(2), .seconds(10), .seconds(60)]
    ) {
        self.shared = shared
        self.kept = kept
        self.mover = mover
        self.availability = availability
        self.retryDelays = retryDelays
    }

    private func service(_ place: Place) -> any RemoteCollectionService<WorkoutSessionModel> { place == .shared ? shared : kept }
    private func place(of id: String) -> Place { held[.kept]?[id] == nil ? .shared : .kept }

    // MARK: - Write

    func saveDocument(_ model: WorkoutSessionModel) async throws {
        let now = place(of: model.id)
        let next: Place = model.isKeptPrivate == true || (now == .kept && !Self.isSharing) ? .kept : .shared
        guard next == .shared || availability.isReady else { throw KeptPrivateError.notReady }

        var session = model
        session.isKeptPrivate = next == .kept ? true : nil
        let moves = held[next.other]?[session.id] != nil
        // Before the write, so that the listener of the place it leaves doesn't take it off the screen.
        held[next.other]?[session.id] = nil
        held[next, default: [:]][session.id] = session
        if moves {
            try mover.move(session, toPrivate: next == .kept)
        } else {
            try await service(next).saveDocument(session)
        }
    }

    func updateDocument(id: String, data: [String: any DMCodableSendable]) async throws {
        try await service(place(of: id)).updateDocument(id: id, data: data)
    }

    func deleteDocument(id: String) async throws {
        try await service(place(of: id)).deleteDocument(id: id)
    }

    // MARK: - Read

    func getCollection() async throws -> [WorkoutSessionModel] {
        try await shared.getCollection() + (availability.isReady ? kept.getCollection() : [])
    }

    func getDocuments(query: QueryBuilder) async throws -> [WorkoutSessionModel] {
        try await shared.getDocuments(query: query) + (availability.isReady ? kept.getDocuments(query: query) : [])
    }

    func getDocument(id: String) async throws -> WorkoutSessionModel { try await service(place(of: id)).getDocument(id: id) }
    func streamDocument(id: String) -> AsyncThrowingStream<WorkoutSessionModel?, Error> { service(place(of: id)).streamDocument(id: id) }

    // Nothing listens with these: the engine uses `streamCollectionChanges`.
    func streamCollection() -> AsyncThrowingStream<[WorkoutSessionModel], Error> { shared.streamCollection() }
    func streamCollection(query: QueryBuilder) -> AsyncThrowingStream<[WorkoutSessionModel], Error> { shared.streamCollection(query: query) }
    func streamCollectionUpdates() -> (updates: AsyncThrowingStream<WorkoutSessionModel, Error>, deletions: AsyncThrowingStream<String, Error>) {
        shared.streamCollectionUpdates()
    }
    func streamCollectionUpdates(query: QueryBuilder) -> (updates: AsyncThrowingStream<WorkoutSessionModel, Error>, deletions: AsyncThrowingStream<String, Error>) {
        shared.streamCollectionUpdates(query: query)
    }

    // MARK: - Listen

    func streamCollectionChanges(query: QueryBuilder?) -> AsyncThrowingStream<CollectionChanges<WorkoutSessionModel>, Error> {
        let (stream, continuation) = AsyncThrowingStream.makeStream(of: CollectionChanges<WorkoutSessionModel>.self)
        // Another account may be listening now.
        held = [:]
        availability.isReady = false
        let feed = Feed { continuation.yield($0) }
        self.feed = feed
        let sharedChanges = shared.streamCollectionChanges(query: query)
        let following = Task { @MainActor in
            do {
                for try await changes in sharedChanges {
                    guard self.feed === feed else { return }
                    self.receive(changes, from: .shared, into: feed)
                }
                continuation.finish()
            } catch {
                continuation.finish(throwing: error)
            }
        }
        let keeping = Task { @MainActor in
            await self.followKept(query: query, into: feed)
        }
        continuation.onTermination = { _ in
            following.cancel()
            keeping.cancel()
        }
        return stream
    }

    private func followKept(query: QueryBuilder?, into feed: Feed) async {
        var failures = 0
        while !Task.isCancelled {
            do {
                for try await changes in kept.streamCollectionChanges(query: query) {
                    guard self.feed === feed else { return }
                    failures = 0
                    availability.isReady = true
                    receive(changes, from: .kept, into: feed)
                }
                return
            } catch {
                guard self.feed === feed, !Task.isCancelled else { return }
                availability.isReady = false
                // The others don't wait for the ones that can't be read.
                answered(.kept, in: feed)
                guard failures < retryDelays.count else { return }
                try? await Task.sleep(for: retryDelays[failures])
                failures += 1
            }
        }
    }

    private func receive(_ changes: CollectionChanges<WorkoutSessionModel>, from place: Place, into feed: Feed) {
        if changes.isComplete { held[place] = [:] }
        for session in changes.upserted { held[place, default: [:]][session.id] = session }
        for id in changes.deletedIds { held[place]?[id] = nil }

        guard feed.answered.count == Place.allCases.count else {
            if changes.isComplete { answered(place, in: feed) }
            return
        }
        if changes.isComplete { return feed.send(everything) }
        // One that left for the other place is still the user's.
        let gone = changes.deletedIds.filter { held[place.other]?[$0] == nil }
        guard !changes.upserted.isEmpty || !gone.isEmpty else { return }
        feed.send(CollectionChanges(upserted: changes.upserted, deletedIds: gone))
    }

    private var everything: CollectionChanges<WorkoutSessionModel> {
        let kept = held[.kept] ?? [:]
        let all = (held[.shared] ?? [:]).merging(kept) { _, kept in kept }
        return CollectionChanges(upserted: Array(all.values), isComplete: true)
    }

    /// The first batch waits for both, so that no workout is missing from it.
    private func answered(_ place: Place, in feed: Feed) {
        let (isNew, _) = feed.answered.insert(place)
        if isNew, feed.answered.count == Place.allCases.count { feed.send(everything) }
    }

    /// One listener's state.
    @MainActor
    private final class Feed {
        let send: (CollectionChanges<WorkoutSessionModel>) -> Void
        var answered: Set<Place> = []

        init(send: @escaping (CollectionChanges<WorkoutSessionModel>) -> Void) { self.send = send }
    }
}
