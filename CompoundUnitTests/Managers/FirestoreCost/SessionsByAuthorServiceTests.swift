//
//  SessionsByAuthorServiceTests.swift
//  CompoundUnitTests
//

import Foundation
import Testing
import SwiftfulDataManagers
@testable import Compound

@Suite("SessionsByAuthorService")
@MainActor
struct SessionsByAuthorServiceTests {

    /// One author's sessions, sent by the test.
    private final class Author: RemoteCollectionService {
        var stored: [WorkoutSessionModel] = []
        var error: Error?
        private(set) var queries: [QueryBuilder] = []
        private(set) var listeners: [AsyncThrowingStream<CollectionChanges<WorkoutSessionModel>, Error>.Continuation] = []

        func getDocuments(query: QueryBuilder) async throws -> [WorkoutSessionModel] {
            queries.append(query)
            if let error { throw error }
            return stored
        }

        func streamCollectionChanges(query: QueryBuilder?) -> AsyncThrowingStream<CollectionChanges<WorkoutSessionModel>, Error> {
            let (stream, continuation) = AsyncThrowingStream.makeStream(of: CollectionChanges<WorkoutSessionModel>.self)
            listeners.append(continuation)
            if let error {
                continuation.finish(throwing: error)
            } else {
                continuation.yield(CollectionChanges(upserted: stored, isComplete: true))
            }
            return stream
        }

        func getCollection() async throws -> [WorkoutSessionModel] { stored }
        func getDocument(id: String) async throws -> WorkoutSessionModel { throw URLError(.fileDoesNotExist) }
        func streamDocument(id: String) -> AsyncThrowingStream<WorkoutSessionModel?, Error> { AsyncThrowingStream { _ in } }
        func saveDocument(_ model: WorkoutSessionModel) async throws { }
        func updateDocument(id: String, data: [String: any DMCodableSendable]) async throws { }
        func deleteDocument(id: String) async throws { }
        func streamCollection() -> AsyncThrowingStream<[WorkoutSessionModel], Error> { AsyncThrowingStream { _ in } }
        func streamCollection(query: QueryBuilder) -> AsyncThrowingStream<[WorkoutSessionModel], Error> { AsyncThrowingStream { _ in } }
        func streamCollectionUpdates() -> (
            updates: AsyncThrowingStream<WorkoutSessionModel, Error>, deletions: AsyncThrowingStream<String, Error>
        ) { (AsyncThrowingStream { _ in }, AsyncThrowingStream { _ in }) }
        func streamCollectionUpdates(query: QueryBuilder) -> (
            updates: AsyncThrowingStream<WorkoutSessionModel, Error>, deletions: AsyncThrowingStream<String, Error>
        ) { (AsyncThrowingStream { _ in }, AsyncThrowingStream { _ in }) }
    }

    private let refusal = NSError(domain: "FIRFirestoreErrorDomain", code: 7)

    private func session(_ id: String, by author: String, daysAgo: Double) -> WorkoutSessionModel {
        WorkoutSessionModel(id: id, authorId: author, name: id, dateCreated: Date(timeIntervalSince1970: 1_800_000_000 - daysAgo * 86_400), exercises: [])
    }

    private func service(_ authors: [String: Author], retryDelays: [Duration] = []) -> SessionsByAuthorService {
        SessionsByAuthorService(retryDelays: retryDelays) { authors[$0] ?? Author() }
    }

    private func feed(_ ids: [String]) -> QueryBuilder {
        FollowingQueries.sessions(QueryBuilder(), followingIds: ids)
    }

    // MARK: The query

    @Test("Each author is asked for their share, newest first, and never by author_id")
    func splitsTheFeedQuery() {
        let plan = SessionsByAuthorQuery(feed(["a", "b", "c", "d"]))
        #expect(plan.authorIds == ["a", "b", "c", "d"])
        #expect(plan.query == QueryBuilder().order(by: "date_created", descending: true).limit(to: 50))
    }

    @Test("Following many people still asks each for a week's training")
    func keepsAFloorForEachAuthor() {
        let plan = SessionsByAuthorQuery(feed((0..<30).map { "user-\($0)" }))
        #expect(plan.query.getLimit() == SessionsByAuthorQuery.fewestPerAuthor)
    }

    @Test("One author keeps the whole limit and the other filters")
    func keepsOneAuthorsQuery() {
        let plan = SessionsByAuthorQuery(QueryBuilder().where("author_id", isEqualTo: "a").where("id", isEqualTo: "s").limit(to: 1))
        #expect(plan.authorIds == ["a"])
        #expect(plan.query == QueryBuilder().where("id", isEqualTo: "s").limit(to: 1))
    }

    @Test("A profile's weeks are asked for from a day on, with no limit")
    func keepsTheFirstDay() {
        let day = Date(timeIntervalSince1970: 1_790_000_000)
        let asked = QueryBuilder().where("author_id", isEqualTo: "a").where("date_created", isGreaterThanOrEqualTo: day).order(by: "date_created", descending: true)
        let plan = SessionsByAuthorQuery(asked)
        #expect(plan.authorIds == ["a"])
        #expect(plan.query == QueryBuilder().where("date_created", isGreaterThanOrEqualTo: day).order(by: "date_created", descending: true))
    }

    // MARK: Reading

    @Test("A refused author has no sessions, and any other failure is passed on")
    func readsWhatItMay() async throws {
        let open = Author(), closed = Author()
        open.stored = [session("s", by: "open", daysAgo: 1)]
        closed.error = refusal
        let service = service(["open": open, "closed": closed])
        #expect(try await service.getDocuments(query: feed(["closed", "open"])).map(\.id) == ["s"])

        closed.error = URLError(.notConnectedToInternet)
        await #expect(throws: URLError.self) { try await service.getDocuments(query: feed(["closed", "open"])) }
    }

    @Test("The first batch holds everyone's sessions, newest first, and leaves out a refused author")
    func firstBatchIsWhole() async throws {
        let ann = Author(), bob = Author(), closed = Author()
        ann.stored = [session("a", by: "ann", daysAgo: 2)]
        bob.stored = [session("b", by: "bob", daysAgo: 1)]
        closed.error = refusal
        let stream = service(["ann": ann, "bob": bob, "closed": closed]).streamCollectionChanges(query: feed(["ann", "closed", "bob"]))
        var changes = stream.makeAsyncIterator()

        let first = try #require(try await changes.next())
        #expect(first.isComplete)
        #expect(first.upserted.map(\.id) == ["b", "a"])

        ann.listeners.last?.yield(CollectionChanges(upserted: [session("a2", by: "ann", daysAgo: 0)], deletedIds: ["a"]))
        let next = try #require(try await changes.next())
        #expect(!next.isComplete)
        #expect(next.upserted.map(\.id) == ["a2"])
        #expect(next.deletedIds == ["a"])
    }

    @Test("A refused author is asked again, for a request accepted a moment ago")
    func asksAgainAfterARefusal() async throws {
        let ann = Author()
        ann.error = refusal
        let stream = service(["ann": ann], retryDelays: [.milliseconds(20)]).streamCollectionChanges(query: feed(["ann"]))
        var changes = stream.makeAsyncIterator()
        #expect(try await changes.next()?.upserted.isEmpty == true)

        ann.error = nil
        ann.stored = [session("a", by: "ann", daysAgo: 0)]
        #expect(try await changes.next()?.upserted.map(\.id) == ["a"])
        #expect(ann.listeners.count == 2)
    }

    @Test("Any other failure ends the stream, so the engine starts it again")
    func passesOnALostListener() async {
        let ann = Author()
        ann.error = URLError(.networkConnectionLost)
        let stream = service(["ann": ann]).streamCollectionChanges(query: feed(["ann"]))
        await #expect(throws: URLError.self) {
            for try await _ in stream { }
        }
    }

    @Test("A listener that starts again takes away what it no longer has")
    func laterCompleteBatchReplaces() {
        var sent: [CollectionChanges<WorkoutSessionModel>] = []
        let merged = MergedSessions(authorIds: ["ann"]) { sent.append($0) }
        let one = session("1", by: "ann", daysAgo: 1), two = session("2", by: "ann", daysAgo: 2)
        merged.receive(CollectionChanges(upserted: [one, two], isComplete: true), from: "ann")
        merged.receive(CollectionChanges(upserted: [one], isComplete: true), from: "ann")
        merged.receive(CollectionChanges(isComplete: true), from: "ann")
        #expect(sent.map(\.isComplete) == [true, false, false])
        #expect(sent.map(\.deletedIds) == [[], ["2"], ["1"]])
    }
}
