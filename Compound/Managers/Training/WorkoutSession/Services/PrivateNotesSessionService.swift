//
//  PrivateNotesSessionService.swift
//  Compound
//
//  The user's own workouts, with their notes kept in a document of their own. The sync engine above it, and so every
//  screen, sees whole workouts.
//

import Foundation
import SwiftfulDataManagers

@MainActor
final class PrivateNotesSessionService: RemoteCollectionService {

    private let sessions: any RemoteCollectionService<WorkoutSessionModel>
    private let notes: any RemoteCollectionService<WorkoutNotes>
    /// When to ask for the notes again after their listener fails.
    private let retryDelays: [Duration]
    private let mover: (any WorkoutNotesMoving)?

    private var stored: [String: WorkoutNotes] = [:]
    /// The notes have answered, so the server lets this account keep them. Until then a workout is saved with its notes
    /// in it, as older versions do, rather than have them refused and lost.
    private var canKeepNotes = false
    private var feed: Feed?

    init(
        sessions: any RemoteCollectionService<WorkoutSessionModel>,
        notes: any RemoteCollectionService<WorkoutNotes>,
        mover: (any WorkoutNotesMoving)? = nil,
        retryDelays: [Duration] = [.seconds(2), .seconds(10), .seconds(60)]
    ) {
        self.sessions = sessions
        self.notes = notes
        self.retryDelays = retryDelays
        self.mover = mover
    }

    // MARK: - Write

    /// The notes go first: a workout is never without them on the server.
    func saveDocument(_ model: WorkoutSessionModel) async throws {
        guard canKeepNotes else { return try await sessions.saveDocument(model) }
        let before = stored[model.id]
        if let new = WorkoutNotes(saving: model, over: before) {
            stored[model.id] = new
            do {
                try await notes.saveDocument(new)
            } catch {
                stored[model.id] = before
                throw error
            }
        }
        if let feed, let held = feed.sessions[model.id] {
            feed.sessions[model.id] = held.withoutNotes
            // A change to the notes alone may not change the workout's document, which then sends nothing.
            if stored[model.id] != before { feed.send(CollectionChanges(upserted: [whole(held.withoutNotes)])) }
        }
        try await sessions.saveDocument(model.withoutNotes)
    }

    func updateDocument(id: String, data: [String: any DMCodableSendable]) async throws {
        try await sessions.updateDocument(id: id, data: data)
    }

    func deleteDocument(id: String) async throws {
        try await sessions.deleteDocument(id: id)
        guard stored[id] != nil else { return }
        stored[id] = nil
        try await notes.deleteDocument(id: id)
    }

    // MARK: - Read

    private func whole(_ session: WorkoutSessionModel) -> WorkoutSessionModel { session.adding(stored[session.id]) }

    func getCollection() async throws -> [WorkoutSessionModel] { try await sessions.getCollection().map { whole($0) } }
    func getDocument(id: String) async throws -> WorkoutSessionModel { whole(try await sessions.getDocument(id: id)) }
    func getDocuments(query: QueryBuilder) async throws -> [WorkoutSessionModel] { try await sessions.getDocuments(query: query).map { whole($0) } }

    func streamDocument(id: String) -> AsyncThrowingStream<WorkoutSessionModel?, Error> {
        mapped(sessions.streamDocument(id: id)) { [weak self] session in session.map { self?.whole($0) ?? $0 } }
    }

    func streamCollection() -> AsyncThrowingStream<[WorkoutSessionModel], Error> {
        mapped(sessions.streamCollection()) { [weak self] held in held.map { self?.whole($0) ?? $0 } }
    }

    func streamCollection(query: QueryBuilder) -> AsyncThrowingStream<[WorkoutSessionModel], Error> {
        mapped(sessions.streamCollection(query: query)) { [weak self] held in held.map { self?.whole($0) ?? $0 } }
    }

    func streamCollectionUpdates() -> (updates: AsyncThrowingStream<WorkoutSessionModel, Error>, deletions: AsyncThrowingStream<String, Error>) {
        let (updates, deletions) = sessions.streamCollectionUpdates()
        return (mapped(updates) { [weak self] in self?.whole($0) ?? $0 }, deletions)
    }

    func streamCollectionUpdates(query: QueryBuilder) -> (updates: AsyncThrowingStream<WorkoutSessionModel, Error>, deletions: AsyncThrowingStream<String, Error>) {
        let (updates, deletions) = sessions.streamCollectionUpdates(query: query)
        return (mapped(updates) { [weak self] in self?.whole($0) ?? $0 }, deletions)
    }

    private func mapped<In: Sendable, Out: Sendable>(
        _ stream: AsyncThrowingStream<In, Error>,
        _ change: @escaping @MainActor (In) -> Out
    ) -> AsyncThrowingStream<Out, Error> {
        let (out, continuation) = AsyncThrowingStream.makeStream(of: Out.self)
        let task = Task { @MainActor in
            do {
                for try await value in stream { continuation.yield(change(value)) }
                continuation.finish()
            } catch {
                continuation.finish(throwing: error)
            }
        }
        continuation.onTermination = { _ in task.cancel() }
        return out
    }

    // MARK: - Listen

    /// What the engine listens with: the workouts, each with its notes, and a workout again when only its notes changed.
    func streamCollectionChanges(query: QueryBuilder?) -> AsyncThrowingStream<CollectionChanges<WorkoutSessionModel>, Error> {
        let (stream, continuation) = AsyncThrowingStream.makeStream(of: CollectionChanges<WorkoutSessionModel>.self)
        // Another account may be listening now.
        stored = [:]
        canKeepNotes = false
        let feed = Feed { continuation.yield($0) }
        self.feed = feed
        let sessionChanges = sessions.streamCollectionChanges(query: query)
        let following = Task { @MainActor in
            do {
                for try await changes in sessionChanges {
                    guard self.feed === feed else { return }
                    self.receive(changes, into: feed)
                }
                continuation.finish()
            } catch {
                continuation.finish(throwing: error)
            }
        }
        let annotating = Task { @MainActor in
            await self.followNotes(for: feed)
        }
        continuation.onTermination = { _ in
            following.cancel()
            annotating.cancel()
        }
        return stream
    }

    private func receive(_ changes: CollectionChanges<WorkoutSessionModel>, into feed: Feed) {
        if changes.isComplete { feed.sessions = [:] }
        for session in changes.upserted { feed.sessions[session.id] = session }
        for id in changes.deletedIds { feed.sessions[id] = nil }
        // The first batch waits for the notes, so no workout opens without them.
        guard feed.notesAnswered else {
            feed.waiting = CollectionChanges(upserted: changes.applied(to: feed.waiting?.upserted ?? []), isComplete: true)
            return
        }
        feed.send(CollectionChanges(upserted: changes.upserted.map { whole($0) }, deletedIds: changes.deletedIds, isComplete: changes.isComplete))
        if changes.isComplete, canKeepNotes { moveOldNotes(of: feed) }
    }

    private func followNotes(for feed: Feed) async {
        var failures = 0
        while !Task.isCancelled {
            do {
                for try await changes in notes.streamCollectionChanges(query: nil) {
                    guard self.feed === feed else { return }
                    failures = 0
                    canKeepNotes = true
                    receive(changes, for: feed)
                }
                return
            } catch {
                guard self.feed === feed, !Task.isCancelled else { return }
                canKeepNotes = false
                // The workouts don't wait for notes that can't be read.
                release(feed)
                guard failures < retryDelays.count else { return }
                try? await Task.sleep(for: retryDelays[failures])
                failures += 1
            }
        }
    }

    private func receive(_ changes: CollectionChanges<WorkoutNotes>, for feed: Feed) {
        let before = stored
        if changes.isComplete { stored = [:] }
        for note in changes.upserted { stored[note.id] = note }
        for id in changes.deletedIds { stored[id] = nil }
        guard feed.notesAnswered else { return release(feed) }
        let changed = Set(before.keys).union(stored.keys).filter { before[$0] != stored[$0] }
        let again = changed.sorted().compactMap { feed.sessions[$0] }.map { whole($0) }
        if !again.isEmpty { feed.send(CollectionChanges(upserted: again)) }
    }

    private func release(_ feed: Feed) {
        feed.notesAnswered = true
        guard let waiting = feed.waiting else { return }
        feed.waiting = nil
        if canKeepNotes { moveOldNotes(of: feed) }
        feed.send(CollectionChanges(upserted: waiting.upserted.map { whole($0) }, isComplete: true))
    }

    /// Once a launch, for the workouts an older version saved with their notes inside.
    private func moveOldNotes(of feed: Feed) {
        let old = feed.sessions.values.filter(\.hasNotes)
        guard let mover, !old.isEmpty else { return }
        Task { @MainActor in
            for session in old {
                guard self.feed === feed, (try? await mover.moveNotes(ofSession: session.id, userId: session.authorId)) != nil else { return }
            }
        }
    }

    /// One listener's state.
    @MainActor
    private final class Feed {
        let send: (CollectionChanges<WorkoutSessionModel>) -> Void
        /// As stored: without the notes kept apart.
        var sessions: [String: WorkoutSessionModel] = [:]
        var notesAnswered = false
        /// What the workouts sent before the notes answered.
        var waiting: CollectionChanges<WorkoutSessionModel>?

        init(send: @escaping (CollectionChanges<WorkoutSessionModel>) -> Void) { self.send = send }
    }
}
