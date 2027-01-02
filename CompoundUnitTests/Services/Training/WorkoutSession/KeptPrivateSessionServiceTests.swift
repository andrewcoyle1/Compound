//
//  KeptPrivateSessionServiceTests.swift
//  CompoundUnitTests
//

import Foundation
import Testing
import SwiftfulDataManagers
@testable import Compound

@Suite("KeptPrivateSessionService")
@MainActor
struct KeptPrivateSessionServiceTests {

    private typealias Remote = PrivateNotesSessionServiceTests.Remote<WorkoutSessionModel>

    /// Takes the workout across in one step, as the batch does: both listeners hear of it, the deletion last.
    private struct Mover: WorkoutMoving {
        let shared: Remote
        let kept: Remote

        func move(_ session: WorkoutSessionModel, toPrivate: Bool) throws {
            (toPrivate ? kept : shared).send(CollectionChanges(upserted: [session]))
            (toPrivate ? shared : kept).send(CollectionChanges(deletedIds: [session.id]))
        }
    }

    @MainActor
    private struct App {
        let shared: Remote
        let kept: Remote
        let manager: WorkoutSessionManager
        let engine: CollectionSyncEngine<WorkoutSessionModel>

        func shown(_ id: String = "s1") -> WorkoutSessionModel? { engine.currentCollection.first { $0.id == id } }
    }

    private func app(shared: [WorkoutSessionModel] = [], kept: [WorkoutSessionModel] = [], keptError: Error? = nil) async -> App {
        let sharedRemote = Remote(shared)
        let keptRemote = Remote(kept)
        keptRemote.error = keptError
        let availability = KeptPrivateAvailability()
        let engine = CollectionSyncEngine<WorkoutSessionModel>(
            remote: KeptPrivateSessionService(
                shared: sharedRemote, kept: keptRemote, mover: Mover(shared: sharedRemote, kept: keptRemote),
                availability: availability, retryDelays: []
            ),
            managerKey: TestManagers.key("kept-private"), enableLocalPersistence: false
        )
        let manager = WorkoutSessionManager(
            likeService: MockWorkoutSessionLikeService(),
            activeWorkoutSessionPersistence: MockLocalDocumentPersistence<WorkoutSessionModel>(),
            userWorkoutSessionSyncEngine: engine,
            followingWorkoutSessionSyncEngine: CollectionGroupSyncEngine<WorkoutSessionModel>(
                remote: MockRemoteCollectionGroupService(collection: []), managerKey: TestManagers.key("following"), enableLocalPersistence: false
            ),
            keptPrivate: availability
        )
        await engine.startListening()
        return App(shared: sharedRemote, kept: keptRemote, manager: manager, engine: engine)
    }

    private func session(_ id: String = "s1", isKept: Bool = false, name: String = "Push") -> WorkoutSessionModel {
        var session = WorkoutSessionModel(
            id: id, authorId: "u1", name: name, dateCreated: Date(timeIntervalSince1970: 1_800_000_000), exercises: []
        )
        session.isKeptPrivate = isKept ? true : nil
        return session
    }

    @Test("The screens see one list, from both places")
    func joins() async {
        let app = await app(shared: [session()], kept: [session("s2", isKept: true)])
        #expect(await TestManagers.eventually { app.engine.currentCollection.count == 2 })
        #expect(app.manager.canKeepWorkoutsPrivate)
    }

    @Test("One finished as private never reaches the place others read")
    func savesApart() async throws {
        let app = await app()
        #expect(await TestManagers.eventually { app.manager.canKeepWorkoutsPrivate })
        try await app.manager.saveWorkoutSession(session(isKept: true))
        #expect(app.shared.stored.isEmpty)
        #expect(app.kept.stored.map(\.id) == ["s1"])
        #expect(await TestManagers.eventually { app.shown()?.isKeptPrivate == true })
    }

    @Test("Where the server doesn't allow it, a private one isn't saved at all, and the rest still are")
    func notReady() async throws {
        let app = await app(shared: [session()], keptError: URLError(.noPermissionsToReadFile))
        #expect(await TestManagers.eventually { app.shown() != nil })
        #expect(!app.manager.canKeepWorkoutsPrivate)
        await #expect(throws: KeptPrivateError.self) { try await app.manager.saveWorkoutSession(session("s2", isKept: true)) }
        #expect(app.shared.stored.map(\.id) == ["s1"])
        try await app.manager.saveWorkoutSession(session("s3"))
        #expect(app.shared.stored.map(\.id) == ["s1", "s3"])
    }

    @Test("Keeping it later takes it across, and it never leaves the screen")
    func movesAcross() async throws {
        let app = await app(shared: [session()])
        #expect(await TestManagers.eventually { app.manager.canKeepWorkoutsPrivate && app.shown() != nil })
        try await app.manager.setKeptPrivate(true, session())
        #expect(app.shared.stored.isEmpty)
        #expect(app.kept.stored.map(\.isKeptPrivate) == [true])
        #expect(await TestManagers.eventually { app.shown()?.isKeptPrivate == true })
    }

    @Test("A copy from before it was kept private can't bring it back; only sharing it does")
    func staleCopy() async throws {
        let app = await app(kept: [session(isKept: true)])
        #expect(await TestManagers.eventually { app.shown() != nil })
        try await app.manager.saveWorkoutSession(session(name: "Push B"))
        #expect(app.shared.stored.isEmpty)
        #expect(app.kept.stored.first?.name == "Push B")
        #expect(app.kept.stored.first?.isKeptPrivate == true)

        try await app.manager.setKeptPrivate(false, session(isKept: true))
        #expect(app.kept.stored.isEmpty)
        #expect(app.shared.stored.map(\.isKeptPrivate) == [nil])
    }

    @Test("Deleting a private one deletes it where it is")
    func deletes() async throws {
        let app = await app(shared: [session()], kept: [session("s2", isKept: true)])
        #expect(await TestManagers.eventually { app.engine.currentCollection.count == 2 })
        try await app.manager.deleteWorkoutSession(id: "s2")
        #expect(app.kept.stored.isEmpty)
        #expect(app.shared.stored.map(\.id) == ["s1"])
        #expect(await TestManagers.eventually { app.shown("s2") == nil })
    }
}
