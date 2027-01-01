//
//  PrivateNotesSessionServiceTests.swift
//  CompoundUnitTests
//

import Foundation
import Testing
import SwiftfulDataManagers
@testable import Compound

@Suite("PrivateNotesSessionService")
@MainActor
struct PrivateNotesSessionServiceTests {

    /// A collection that answers as Firestore's listener does: a save comes straight back, unless it changed nothing.
    private final class Remote<T: DataSyncModelProtocol & Equatable>: RemoteCollectionService {
        private(set) var stored: [T]
        var error: Error?
        private var listeners: [AsyncThrowingStream<CollectionChanges<T>, Error>.Continuation] = []

        init(_ stored: [T] = []) { self.stored = stored }

        func send(_ changes: CollectionChanges<T>) {
            stored = changes.applied(to: stored)
            listeners.forEach { $0.yield(changes) }
        }

        func saveDocument(_ model: T) async throws {
            if let error { throw error }
            guard !stored.contains(model) else { return }
            send(CollectionChanges(upserted: [model]))
        }

        func deleteDocument(id: String) async throws { send(CollectionChanges(deletedIds: [id])) }

        func streamCollectionChanges(query: QueryBuilder?) -> AsyncThrowingStream<CollectionChanges<T>, Error> {
            let (stream, continuation) = AsyncThrowingStream.makeStream(of: CollectionChanges<T>.self)
            if let error {
                continuation.finish(throwing: error)
            } else {
                listeners.append(continuation)
                continuation.yield(CollectionChanges(upserted: stored, isComplete: true))
            }
            return stream
        }

        func getCollection() async throws -> [T] { stored }
        func getDocuments(query: QueryBuilder) async throws -> [T] { stored }
        func getDocument(id: String) async throws -> T {
            guard let found = stored.first(where: { $0.id == id }) else { throw URLError(.fileDoesNotExist) }
            return found
        }
        func updateDocument(id: String, data: [String: any DMCodableSendable]) async throws { }
        func streamDocument(id: String) -> AsyncThrowingStream<T?, Error> { AsyncThrowingStream { _ in } }
        func streamCollection() -> AsyncThrowingStream<[T], Error> { AsyncThrowingStream { _ in } }
        func streamCollection(query: QueryBuilder) -> AsyncThrowingStream<[T], Error> { AsyncThrowingStream { _ in } }
        func streamCollectionUpdates() -> (updates: AsyncThrowingStream<T, Error>, deletions: AsyncThrowingStream<String, Error>) {
            (AsyncThrowingStream { _ in }, AsyncThrowingStream { _ in })
        }
        func streamCollectionUpdates(query: QueryBuilder) -> (updates: AsyncThrowingStream<T, Error>, deletions: AsyncThrowingStream<String, Error>) {
            (AsyncThrowingStream { _ in }, AsyncThrowingStream { _ in })
        }
    }

    @MainActor
    private struct App {
        let sessions: Remote<WorkoutSessionModel>
        let notes: Remote<WorkoutNotes>
        let engine: CollectionSyncEngine<WorkoutSessionModel>

        func shown(_ id: String = "s1") -> WorkoutSessionModel? { engine.currentCollection.first { $0.id == id } }
    }

    private func app(sessions: [WorkoutSessionModel] = [], notes: [WorkoutNotes] = [], notesError: Error? = nil) async -> App {
        let sessionRemote = Remote(sessions)
        let noteRemote = Remote(notes)
        noteRemote.error = notesError
        let service = PrivateNotesSessionService(sessions: sessionRemote, notes: noteRemote, retryDelays: [])
        let engine = CollectionSyncEngine<WorkoutSessionModel>(
            remote: service, managerKey: TestManagers.key("private-notes"), enableLocalPersistence: false
        )
        await engine.startListening()
        return App(sessions: sessionRemote, notes: noteRemote, engine: engine)
    }

    private func session(note: String? = nil, bench: String? = nil, name: String = "Push") -> WorkoutSessionModel {
        WorkoutSessionModel(
            id: "s1", authorId: "u1", name: name, dateCreated: Date(timeIntervalSince1970: 1_800_000_000), notes: note,
            exercises: [
                WorkoutExerciseModel(
                    id: "bench", authorId: "u1", templateId: "bench_press", name: "Bench", trackingMode: .weightReps,
                    index: 1, notes: bench, sets: []
                )
            ]
        )
    }

    private func kept(_ note: String?, bench: String? = nil) -> WorkoutNotes {
        WorkoutNotes(
            sessionId: "s1", authorId: "u1", notes: note, exerciseNotes: bench.map { ["bench": $0] },
            dateModified: Date(timeIntervalSince1970: 1_800_000_000)
        )
    }

    // MARK: Saving

    @Test("A saved workout carries no note, and the screens still show both")
    func partsTheNotes() async throws {
        let app = await app()
        try await app.engine.saveDocument(session(note: "Felt strong", bench: "Grip slipped"))

        #expect(app.sessions.stored == [session()])
        #expect(app.notes.stored == [kept("Felt strong", bench: "Grip slipped")])
        #expect(await TestManagers.eventually { app.shown() == session(note: "Felt strong", bench: "Grip slipped") })
    }

    @Test("A workout without notes writes no notes document")
    func writesNothingForNone() async throws {
        let app = await app()
        try await app.engine.saveDocument(session())
        #expect(app.sessions.stored == [session()])
        #expect(app.notes.stored.isEmpty)
    }

    @Test("A change to the note alone reaches the screen, though the workout's document doesn't change")
    func showsAChangedNote() async throws {
        let app = await app(sessions: [session()], notes: [kept("Before")])
        #expect(app.shown()?.notes == "Before")
        try await app.engine.saveDocument(session(note: "After"))
        #expect(await TestManagers.eventually { app.shown()?.notes == "After" })
    }

    @Test("A cleared note is stored empty and shows as none")
    func clears() async throws {
        let app = await app(sessions: [session()], notes: [kept("Before", bench: "Slow")])
        try await app.engine.saveDocument(session())
        #expect(app.notes.stored == [kept("", bench: "")])
        #expect(await TestManagers.eventually { app.shown() == session() })
    }

    @Test("Deleting a workout deletes its notes")
    func deletes() async throws {
        let app = await app(sessions: [session()], notes: [kept("Before")])
        try await app.engine.deleteDocument(id: "s1")
        #expect(app.sessions.stored.isEmpty && app.notes.stored.isEmpty)
    }

    @Test("Where the server won't keep notes, the workout is shown and saved with its own")
    func keepsNotesInsideWhenRefused() async throws {
        let app = await app(sessions: [session(note: "Old")], notesError: NSError(domain: "FIRFirestoreErrorDomain", code: 7))
        #expect(app.shown()?.notes == "Old")
        try await app.engine.saveDocument(session(note: "New"))
        #expect(app.sessions.stored == [session(note: "New")])
        #expect(app.notes.stored.isEmpty)
    }

    // MARK: Reading

    @Test("The first workouts on screen already have their notes")
    func firstBatchHasNotes() async {
        let app = await app(sessions: [session()], notes: [kept("Felt strong", bench: "Grip slipped")])
        #expect(app.shown() == session(note: "Felt strong", bench: "Grip slipped"))
    }

    @Test("A note an older version left in the workout wins, and goes at the next save")
    func olderVersionsNote() async throws {
        let app = await app(sessions: [session(note: "From the old app")], notes: [kept("Before", bench: "Slow")])
        #expect(app.shown() == session(note: "From the old app", bench: "Slow"))

        try await app.engine.saveDocument(session(note: "From the old app", bench: "Slow", name: "Push A"))
        #expect(app.sessions.stored == [session(name: "Push A")])
        #expect(app.notes.stored.first?.notes == "From the old app")
    }

    @Test("A note from another device reaches a workout already on screen")
    func noteFromElsewhere() async {
        let app = await app(sessions: [session()])
        app.notes.send(CollectionChanges(upserted: [kept("From the iPad")]))
        #expect(await TestManagers.eventually { app.shown()?.notes == "From the iPad" })
    }

    // MARK: Moving old notes

    private final class Mover: WorkoutNotesMoving {
        private(set) var moved: [String] = []
        func moveNotes(ofSession id: String, userId: String) async throws { moved.append("\(userId)/\(id)") }
    }

    @Test("Only a workout with its notes inside is moved, and only where the server keeps notes", arguments: [true, false])
    func movesOldNotes(keepsNotes: Bool) async {
        let mover = Mover()
        let noteRemote = Remote<WorkoutNotes>()
        if !keepsNotes { noteRemote.error = URLError(.noPermissionsToReadFile) }
        let plain = WorkoutSessionModel(id: "s2", authorId: "u1", name: "Pull", dateCreated: .now, exercises: [])
        let service = PrivateNotesSessionService(
            sessions: Remote([session(bench: "Slow"), plain]), notes: noteRemote, mover: mover, retryDelays: []
        )
        let engine = CollectionSyncEngine<WorkoutSessionModel>(
            remote: service, managerKey: TestManagers.key("private-notes"), enableLocalPersistence: false
        )
        await engine.startListening()
        if keepsNotes { await TestManagers.eventually { !mover.moved.isEmpty } }
        #expect(mover.moved == (keepsNotes ? ["u1/s1"] : []))
    }

    @Test("A move takes out the notes and leaves every other field as stored")
    func moveWrites() throws {
        let stored: [String: Any] = [
            "id": "s1", "notes": "Felt strong", "field_of_a_newer_version": 7,
            "exercises": [["id": "bench", "notes": "Slow", "another": true], ["id": "row"]]
        ]
        let move = try #require(WorkoutNotesMove(session: stored, id: "s1", userId: "u1"))
        #expect(move.notes["notes"] as? String == "Felt strong")
        #expect(move.notes["exercise_notes"] as? [String: String] == ["bench": "Slow"])
        #expect(move.notes["session_id"] as? String == "s1" && move.notes["author_id"] as? String == "u1")
        #expect(Set(move.session.keys) == ["notes", "exercises"])
        let exercises = try #require(move.session["exercises"] as? [[String: Any]])
        #expect(exercises.map { Set($0.keys) } == [["id", "another"], ["id"]])
        #expect(WorkoutNotesMove(session: ["id": "s1", "exercises": [["id": "row"]]], id: "s1", userId: "u1") == nil)
    }
}
