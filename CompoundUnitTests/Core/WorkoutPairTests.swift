//
//  WorkoutPairTests.swift
//  CompoundUnitTests
//

import SwiftUI
import Testing
@testable import Compound

/// Past Workouts asks about two that look like one, and holds a deleted one for thirty days.
@MainActor
struct WorkoutPairTests {

    private final class Interactor: SpyGlobalInteractor, WorkoutHistoryInteractor {
        var currentUser: UserModel? = UserModel(userId: "me")
        var workoutSessions: [WorkoutSessionModel] = []
        private(set) var changes: [String] = []
        var saveError: Error?

        func saveWorkoutSession(_ session: WorkoutSessionModel) async throws {
            if let saveError { throw saveError }
            changes.append("save \(session.id)")
            workoutSessions.removeAll { $0.id == session.id }
            workoutSessions.append(session)
        }

        func deleteWorkoutSession(id: String) async throws {
            changes.append("delete \(id)")
            workoutSessions.removeAll { $0.id == id }
        }

        func syncAllRemoteDataIfLoggedIn() async { }
    }

    private final class Router: WorkoutHistoryRouter {
        let router: AnyRouter = TestRouting.anyRouter
        private(set) var alertTitles: [String] = []
        func showDevSettingsView() { }
        func showWorkoutSessionDetailView(delegate: WorkoutSessionDetailDelegate) { }
        func showSimpleAlert(title: String, subtitle: String?) { alertTitles.append(title) }
    }

    private struct Screen {
        let presenter: WorkoutHistoryPresenter
        let interactor: Interactor
        let router: Router
        let store: DeletedWorkouts
    }

    private let start = Date(timeIntervalSince1970: 1_766_000_000)

    private func screen(_ sessions: [WorkoutSessionModel]) -> Screen {
        let root = URL.temporaryDirectory.appending(path: "deleted-\(UUID().uuidString)")
        let interactor = Interactor()
        interactor.workoutSessions = sessions
        let router = Router()
        return Screen(
            presenter: WorkoutHistoryPresenter(
                interactor: interactor, router: router, now: start.addingTimeInterval(86_400),
                defaults: TestManagers.scratchDefaults("pairs-\(UUID().uuidString)"), deletedRoot: root
            ),
            interactor: interactor,
            router: router,
            store: DeletedWorkouts(userId: "me", root: root)
        )
    }

    /// Minutes from `start`.
    private func session(_ id: String, name: String = "Push", from: Double, to end: Double, sets: Int, templateId: String = "bench") -> WorkoutSessionModel {
        let begun = start.addingTimeInterval(from * 60)
        let logged = (0..<sets).map {
            WorkoutSetModel(
                id: "\(id)-\($0)", authorId: "me", index: $0 + 1, reps: 8, weightKg: 80, isWarmup: false,
                completedAt: begun.addingTimeInterval(60), dateCreated: begun
            )
        }
        return WorkoutSessionModel(
            id: id, authorId: "me", name: name, dateCreated: begun, endedAt: start.addingTimeInterval(end * 60),
            exercises: [
                WorkoutExerciseModel(id: "\(id)-e", authorId: "me", templateId: templateId, name: "Bench", trackingMode: .weightReps, index: 1, sets: logged)
            ]
        )
    }

    // MARK: - Which ones look alike

    @Test("Test Two That Overlap By Half Are Asked About, And Less Is Not")
    func testOverlap() throws {
        let long = session("a", from: 0, to: 60, sets: 5)
        let inside = session("b", name: "Strength", from: 20, to: 64, sets: 0)
        let pair = try #require(WorkoutPair.all(in: [inside, long]).first)
        #expect(pair.kind == .twice)
        #expect(pair.fuller.id == "a")
        #expect(pair.overlap == 40 * 60)

        #expect(WorkoutPair.all(in: [long, session("b", from: 50, to: 90, sets: 5)]).isEmpty)
    }

    @Test("Test The Same Workout Begun Again Soon After Is One In Two Parts")
    func testParts() {
        let first = session("a", from: 0, to: 40, sets: 5)
        #expect(WorkoutPair.all(in: [first, session("b", from: 49, to: 60, sets: 2)]).map(\.kind) == [.parts])
        #expect(WorkoutPair.all(in: [first, session("b", from: 71, to: 90, sets: 2)]).isEmpty)
        #expect(WorkoutPair.all(in: [first, session("b", name: "Legs", from: 49, to: 60, sets: 2)]).isEmpty)
    }

    // MARK: - Joining

    @Test("Test Joined Parts Keep Every Set And Leave The Time Between Out")
    func testJoined() throws {
        var first = session("a", from: 0, to: 40, sets: 5)
        first.notes = "Good"
        var second = session("b", from: 49, to: 60, sets: 2)
        second.exercises += session("c", from: 49, to: 60, sets: 3, templateId: "row").exercises
        second.stravaActivityId = 7
        let whole = try #require(WorkoutPair.all(in: [first, second]).first).joined
        #expect(whole.id == "a")
        #expect(whole.exercises.map(\.sets.count) == [7, 3])
        #expect(whole.exercises.map(\.index) == [1, 2])
        #expect(whole.exercises[0].sets.map(\.index) == Array(1...7))
        #expect(whole.activeDuration == TimeInterval(51 * 60))
        #expect(whole.notes == "Good")
        #expect(whole.stravaActivityId == 7)
    }

    @Test("Test The Whole Is Saved Before Its Second Part Goes")
    func testJoinSaves() async throws {
        let screen = screen([session("a", from: 0, to: 40, sets: 5), session("b", from: 49, to: 60, sets: 2)])
        let pair = try #require(screen.presenter.pair)
        await screen.presenter.onJoinPressed(pair)
        #expect(screen.interactor.changes == ["save a", "delete b"])
        #expect(screen.presenter.pair == nil)
    }

    @Test("Test A Join That Can't Be Saved Deletes Nothing")
    func testJoinFails() async throws {
        let screen = screen([session("a", from: 0, to: 40, sets: 5), session("b", from: 49, to: 60, sets: 2)])
        screen.interactor.saveError = URLError(.cannotWriteToFile)
        await screen.presenter.onJoinPressed(try #require(screen.presenter.pair))
        #expect(screen.interactor.changes.isEmpty)
        #expect(screen.interactor.workoutSessions.count == 2)
        #expect(screen.router.alertTitles.count == 1)
    }

    @Test("Test Two Workouts Are Asked About Once")
    func testApart() throws {
        let screen = screen([session("a", from: 0, to: 40, sets: 5), session("b", from: 49, to: 60, sets: 2)])
        screen.presenter.onKeepApartPressed(try #require(screen.presenter.pair))
        #expect(screen.presenter.pair == nil)
        #expect(screen.interactor.changes.isEmpty)
    }

    // MARK: - Putting one back

    @Test("Test The One Not Kept Can Be Put Back")
    func testKeepOneAndPutBack() async throws {
        var emptier = session("b", from: 5, to: 40, sets: 1)
        emptier.likedByUserIds = ["friend"]
        let screen = screen([session("a", from: 0, to: 40, sets: 5), emptier])
        let pair = try #require(screen.presenter.pair)
        await screen.presenter.onKeepOnePressed(pair, keeping: pair.fuller)
        #expect(screen.interactor.workoutSessions.map(\.id) == ["a"])
        let deleted = try #require(screen.presenter.deleted.first)
        #expect(deleted.session.exercises == emptier.exercises)

        await screen.presenter.onPutBackPressed(deleted)
        let back = try #require(screen.interactor.workoutSessions.first { $0.id == "b" })
        #expect(back.exercises == emptier.exercises)
        #expect(back.endedAt == emptier.endedAt)
        #expect(back.likedByUserIds.isEmpty)
        #expect(screen.presenter.deleted.isEmpty)
    }

    @Test("Test A Deleted One Goes For Good After Thirty Days")
    func testThirtyDays() throws {
        let store = screen([]).store
        try store.keep(session("a", from: 0, to: 40, sets: 5), at: start)
        #expect(store.all(now: start.addingTimeInterval(29.5 * 86_400)).first?.daysLeft(now: start.addingTimeInterval(29.5 * 86_400)) == 1)
        #expect(store.all(now: start.addingTimeInterval(30 * 86_400)).isEmpty)
        // It isn't only hidden.
        #expect(store.all(now: start).isEmpty)
    }

    // MARK: - Pounds in a kilo gym

    private func bench(_ id: String, _ weights: [Double]) -> WorkoutSessionModel {
        var workout = session(id, from: 0, to: 40, sets: weights.count)
        for (index, weight) in weights.enumerated() { workout.exercises[0].sets[index].weightKg = weight }
        return workout
    }

    @Test("Test Weights That Are Usual Once Read As Pounds Are Asked About")
    func testPounds() throws {
        let usual = [bench("old", [80, 80, 77.5])]
        var typed = bench("new", [40, 175, 175, 170])
        let slip = try #require(PoundsSlip.find(in: typed, history: usual) { _ in true })
        #expect(slip.weights == [175, 175, 170])
        slip.fix(&typed)
        #expect(typed.exercises[0].sets.compactMap(\.weightKg).map { ($0 * 10).rounded() / 10 } == [40, 79.4, 79.4, 77.1])

        // Pounds are what they log, a better day, and a slip of the finger.
        #expect(PoundsSlip.find(in: bench("new", [175]), history: usual) { _ in false } == nil)
        #expect(PoundsSlip.find(in: bench("new", [90]), history: usual) { _ in true } == nil)
        #expect(PoundsSlip.find(in: bench("new", [800]), history: usual) { _ in true } == nil)
        #expect(PoundsSlip.find(in: bench("new", [175]), history: []) { _ in true } == nil)
    }

    // MARK: - One that was never logged

    /// The list to pick from once quit the app: its filter remembers what it has seen, so it may only run once.
    @Test("Test The Usual Workouts Are Each Listed Once, The Latest First")
    func testTheUsualWorkoutsAreEachListedOnceTheLatestFirst() {
        let presenter = screen([
            session("first", name: "Push", from: 0, to: 40, sets: 3),
            session("second", name: "Pull", from: 100, to: 140, sets: 3),
            session("third", name: "Push", from: 200, to: 240, sets: 3)
        ]).presenter

        #expect(presenter.usualWorkouts.map(\.id) == ["third", "second"])
    }

    @Test("Test Only The Six Latest Usual Workouts Are Listed")
    func testOnlyTheSixLatestUsualWorkoutsAreListed() {
        let sessions = (0..<8).map { session("\($0)", name: "Day \($0)", from: Double($0) * 100, to: Double($0) * 100 + 40, sets: 3) }

        #expect(screen(sessions).presenter.usualWorkouts.map(\.id) == ["7", "6", "5", "4", "3", "2"])
    }
}
