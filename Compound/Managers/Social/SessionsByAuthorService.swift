//
//  SessionsByAuthorService.swift
//  Compound
//
//  Reads other people's workouts from each person's own `users/{uid}/workout_sessions`. The server
//  decides who may see a private account's workouts from that path, so it no longer answers a query
//  over everyone's at once.
//

import Foundation
import SwiftfulDataManagers

/// Stands where the collection group did: a query names its authors by `author_id`, and each author
/// gets a query of their own. Someone whose workouts the server refuses counts as having none, so one
/// private account does not empty the feed.
@MainActor
final class SessionsByAuthorService: RemoteCollectionGroupService {

    /// When to ask again after a refusal. An accepted request reaches the follower's profile and the
    /// list that lets them read at nearly the same time, and the first can arrive before the second.
    private let retryDelays: [Duration]
    private let sessionsOf: (String) -> any RemoteCollectionService<WorkoutSessionModel>

    init(
        retryDelays: [Duration] = [.seconds(2), .seconds(10), .seconds(60)],
        sessionsOf: @escaping (String) -> any RemoteCollectionService<WorkoutSessionModel> = { authorId in
            FirebaseRemoteCollectionService(collectionPath: { "users/\(authorId)/workout_sessions" })
        }
    ) {
        self.retryDelays = retryDelays
        self.sessionsOf = sessionsOf
    }

    func getDocuments(query: QueryBuilder) async throws -> [WorkoutSessionModel] {
        let plan = SessionsByAuthorQuery(query)
        var found: [WorkoutSessionModel] = []
        for authorId in plan.authorIds {
            do {
                found += try await sessionsOf(authorId).getDocuments(query: plan.query)
            } catch where Self.isRefusal(error) {
                continue
            }
        }
        return found
    }

    func streamCollectionChanges(query: QueryBuilder) -> AsyncThrowingStream<CollectionChanges<WorkoutSessionModel>, Error> {
        let plan = SessionsByAuthorQuery(query)
        let (stream, continuation) = AsyncThrowingStream.makeStream(of: CollectionChanges<WorkoutSessionModel>.self)
        guard !plan.authorIds.isEmpty else {
            continuation.yield(CollectionChanges(isComplete: true))
            return stream
        }
        let merged = MergedSessions(authorIds: plan.authorIds) { continuation.yield($0) }
        let listeners = plan.authorIds.map { authorId in
            Task { @MainActor in
                do {
                    try await self.follow(authorId, query: plan.query, into: merged)
                } catch {
                    // Anything but a refusal, such as a lost listener: the engine starts them all again.
                    continuation.finish(throwing: error)
                }
            }
        }
        continuation.onTermination = { _ in listeners.forEach { $0.cancel() } }
        return stream
    }

    private func follow(_ authorId: String, query: QueryBuilder, into merged: MergedSessions) async throws {
        var refusals = 0
        while !Task.isCancelled {
            do {
                for try await changes in sessionsOf(authorId).streamCollectionChanges(query: query) {
                    refusals = 0
                    merged.receive(changes, from: authorId)
                }
                return
            } catch where Self.isRefusal(error) {
                merged.receive(CollectionChanges(isComplete: true), from: authorId)
                guard refusals < retryDelays.count else { return }
                try? await Task.sleep(for: retryDelays[refusals])
                refusals += 1
            }
        }
    }

    func streamCollection(query: QueryBuilder) -> AsyncThrowingStream<[WorkoutSessionModel], Error> {
        let changes = streamCollectionChanges(query: query)
        let (stream, continuation) = AsyncThrowingStream.makeStream(of: [WorkoutSessionModel].self)
        let task = Task { @MainActor in
            var held: [WorkoutSessionModel] = []
            do {
                for try await change in changes {
                    held = change.applied(to: held)
                    continuation.yield(held)
                }
                continuation.finish()
            } catch {
                continuation.finish(throwing: error)
            }
        }
        continuation.onTermination = { _ in task.cancel() }
        return stream
    }

    func streamCollectionUpdates(query: QueryBuilder) -> (
        updates: AsyncThrowingStream<WorkoutSessionModel, Error>,
        deletions: AsyncThrowingStream<String, Error>
    ) {
        let changes = streamCollectionChanges(query: query)
        let (updates, updated) = AsyncThrowingStream.makeStream(of: WorkoutSessionModel.self)
        let (deletions, deleted) = AsyncThrowingStream.makeStream(of: String.self)
        let task = Task { @MainActor in
            do {
                for try await change in changes {
                    change.upserted.forEach { updated.yield($0) }
                    change.deletedIds.forEach { deleted.yield($0) }
                }
                updated.finish()
                deleted.finish()
            } catch {
                updated.finish(throwing: error)
                deleted.finish(throwing: error)
            }
        }
        updated.onTermination = { _ in task.cancel() }
        deleted.onTermination = { _ in task.cancel() }
        return (updates, deletions)
    }

    /// Firestore's `permissionDenied`, matched on its domain and code so a test needs no Firebase.
    static func isRefusal(_ error: Error) -> Bool {
        let error = error as NSError
        return error.domain == "FIRFirestoreErrorDomain" && error.code == 7
    }
}

/// A query over several authors' sessions, as the authors it names and the query to ask of each.
struct SessionsByAuthorQuery {
    /// What each author is asked for at least, however many share the limit: more than a week's training.
    static let fewestPerAuthor = 10

    let authorIds: [String]
    let query: QueryBuilder

    /// Knows what the app asks: equal to, from a date on, order and limit. Anything else would change what comes back.
    init(_ query: QueryBuilder) {
        let authorField = WorkoutSessionModel.CodingKeys.authorId.rawValue
        let authors = query.getFilters().first { $0.field == authorField }?.value
        let authorIds = (authors as? [String]) ?? (authors as? String).map { [$0] } ?? []
        let each = QueryBuilder()
        for operation in query.getOperations() {
            switch operation {
            case .filter(let filter) where filter.field == authorField:
                continue
            case .filter(let filter) where filter.operator == .isEqualTo:
                each.where(filter.field, isEqualTo: filter.value)
            case .filter(let filter) where filter.operator == .isGreaterThanOrEqualTo:
                each.where(filter.field, isGreaterThanOrEqualTo: filter.value)
            case .order(let order):
                each.order(by: order.field, descending: order.descending)
            case .limit(let limit):
                each.limit(to: authorIds.count > 1 ? max(Self.fewestPerAuthor, limit / authorIds.count) : limit)
            default:
                assertionFailure("SessionsByAuthorService can't split this query by author: \(operation)")
            }
        }
        self.authorIds = authorIds
        self.query = each
    }
}

/// Several authors' listeners as one: a first batch with everyone's sessions in it, then the changes.
@MainActor
final class MergedSessions {
    private var waitingFor: Set<String>
    private var firstBatch: [WorkoutSessionModel] = []
    private var heldIds: [String: Set<String>] = [:]
    private let send: (CollectionChanges<WorkoutSessionModel>) -> Void

    init(authorIds: [String], send: @escaping (CollectionChanges<WorkoutSessionModel>) -> Void) {
        waitingFor = Set(authorIds)
        self.send = send
    }

    func receive(_ changes: CollectionChanges<WorkoutSessionModel>, from authorId: String) {
        let held = heldIds[authorId] ?? []
        let arrived = Set(changes.upserted.map(\.id))
        // A listener that starts again sends everything it has, so what it no longer has is gone.
        let deletedIds = changes.isComplete ? held.subtracting(arrived).sorted() : changes.deletedIds
        heldIds[authorId] = held.union(arrived).subtracting(deletedIds)
        let news = CollectionChanges(upserted: changes.upserted, deletedIds: deletedIds)

        guard !waitingFor.isEmpty else {
            if !news.isEmpty { send(news) }
            return
        }
        firstBatch = news.applied(to: firstBatch)
        waitingFor.remove(authorId)
        guard waitingFor.isEmpty else { return }
        send(CollectionChanges(upserted: firstBatch.sorted { $0.dateCreated > $1.dateCreated }, isComplete: true))
        firstBatch = []
    }
}
