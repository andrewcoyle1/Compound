//
//  PastRunsTests.swift
//  CompoundUnitTests
//

import Foundation
import Testing
@testable import Compound

/// Runs and rides read from Apple Health, and what becomes of copies, lifts and silence.
@MainActor
struct PastRunsTests {

    private final class Interactor: SpyGlobalInteractor, PastRunsInteractor {
        var currentUser: UserModel? = UserModel(userId: "me", submittedDistanceUnitPreference: .kilometers)
        var workoutSessions: [WorkoutSessionModel] = []
        var activities: [HealthActivity] = []
        var readError: Error?
        var askError: Error?
        private(set) var asked = 0
        private(set) var reads = 0

        func canRequestHealthDataAuthorisation() -> Bool { true }
        func requestHealthKitAuthorisation(for scope: HealthDataScope) async throws {
            #expect(scope == .runs)
            if let askError { throw askError }
            asked += 1
        }
        func readHealthActivities() async throws -> [HealthActivity] {
            reads += 1
            if let readError { throw readError }
            return activities
        }
        /// Health changes once, then the screen goes.
        func healthActivityChanges() -> AsyncStream<Void> {
            AsyncStream { continuation in
                continuation.yield()
                continuation.finish()
            }
        }
    }

    private final class Router: GlobalRouter {
        let router: AnyRouter = TestRouting.anyRouter
        private(set) var failures: [String] = []
        func showAlert(title: String, error: Error) { failures.append(title) }
    }

    private let interactor = Interactor()
    private let router = Router()
    private let defaults = TestManagers.scratchDefaults("past-runs")

    private func makePresenter() -> PastRunsPresenter {
        PastRunsPresenter(interactor: interactor, router: router, defaults: defaults, locale: Locale(identifier: "en_GB"))
    }

    private func date(_ hour: Int, _ minute: Int = 0) -> Date { TrainingTabFixture.date(day: 12, hour: hour, minute: minute) }

    private func activity(
        _ kind: HealthActivity.Kind = .run, at start: Date, minutes: Double = 33, meters: Double? = 6_200, source: String = "Watch"
    ) -> HealthActivity {
        HealthActivity(
            id: UUID(), kind: kind, start: start, end: start.addingTimeInterval(minutes * 60), duration: minutes * 60,
            distanceMeters: meters, source: source
        )
    }

    // MARK: - Copies

    @Test("Test A Run Two Apps Saved Is Shown Once, By The One That Knows More")
    func testCopies() {
        var watch = activity(at: date(8))
        watch.heartRate = 151
        let app = activity(at: date(8, 2), minutes: 32, source: "Running app")
        let log = HealthActivityLog(activities: [app, watch], workouts: [])
        #expect(log.entries.map(\.id) == [watch.id])
        #expect(log.entries.first?.copies == [app])
    }

    @Test("Test Two Runs Stay Two")
    func testNotCopies() {
        let first = activity(at: date(8))
        #expect(!HealthActivityLog.isCopy(activity(at: date(8, 6), source: "App"), of: first))
        #expect(!HealthActivityLog.isCopy(activity(at: date(8), minutes: 25, source: "App"), of: first))
        #expect(!HealthActivityLog.isCopy(activity(.ride, at: date(8), source: "App"), of: first))
        #expect(!HealthActivityLog.isCopy(activity(at: date(8)), of: first))
    }

    @Test("Test They're Two Runs Is Remembered")
    func testApart() async throws {
        interactor.activities = [activity(at: date(8)), activity(at: date(8, 1), source: "App")]
        let presenter = makePresenter()
        await presenter.onConnectPressed()
        await presenter.read()
        let entry = try #require(presenter.entries(in: date(8)).first)
        #expect(presenter.entries(in: date(8)).count == 1)

        presenter.onApartPressed(entry)
        #expect(presenter.entries(in: date(8)).count == 2)

        let again = makePresenter()
        await again.read()
        #expect(again.entries(in: date(8)).count == 2)
    }

    // MARK: - Lifts

    @Test("Test A Lift The Watch Saved Is Matched To The Workout Logged Then")
    func testLift() {
        let push = TrainingTabFixture.session(id: "push", name: "Push B", on: date(18))
        let ended = push.endedAt ?? push.dateCreated
        let minutes = ended.timeIntervalSince(push.dateCreated) / 60
        let during = activity(.lift, at: push.dateCreated, minutes: minutes, meters: nil)
        let morning = activity(.lift, at: date(7), minutes: 30, meters: nil)
        let run = activity(at: push.dateCreated, minutes: minutes)
        let log = HealthActivityLog(activities: [during, morning, run], workouts: [push])
        let named = log.entries.filter { $0.loggedAs != nil }
        #expect(log.entries.count == 3)
        #expect(named.map(\.id) == [during.id])
        #expect(named.first?.loggedAs == "Push B")
    }

    @Test("Test Lifts Aren't Counted As Runs")
    func testCount() async {
        interactor.activities = [
            activity(at: date(8)), activity(.ride, at: date(12)), activity(.swim, at: date(7)), activity(.lift, at: date(18), meters: nil)
        ]
        let presenter = makePresenter()
        await presenter.onConnectPressed()
        await presenter.read()
        let entries = presenter.entries(in: date(8))
        #expect(entries.count == 4)
        #expect(presenter.count(of: entries) == 3)
        #expect(presenter.entries(in: TrainingTabFixture.date(month: 2, day: 12)).isEmpty)
    }

    // MARK: - Reading

    @Test("Test Nothing Is Read Until Health Is Connected")
    func testConnect() async {
        let presenter = makePresenter()
        #expect(presenter.stage == .connect)
        await presenter.follow()
        #expect(interactor.reads == 0)

        interactor.askError = URLError(.unknown)
        await presenter.onConnectPressed()
        #expect(presenter.stage == .connect)
        #expect(router.failures.count == 1)

        interactor.askError = nil
        await presenter.onConnectPressed()
        #expect(presenter.stage == .loading)
        #expect(makePresenter().isConnected)
    }

    @Test("Test What Changes In Health Changes Here")
    func testChanges() async {
        let run = activity(at: date(8), meters: 4_800)
        interactor.activities = [run]
        let presenter = makePresenter()
        await presenter.onConnectPressed()
        await presenter.follow()
        #expect(interactor.reads == 2)
        #expect(presenter.entries(in: date(8)).map { presenter.figure($0.activity) } == ["4.8 km"])

        interactor.activities[0].distanceMeters = 5_000
        await presenter.read()
        #expect(presenter.entries(in: date(8)).map { presenter.figure($0.activity) } == ["5 km"])
    }

    /// iOS never says that reading was refused, so none at all only looks wrong once there were some.
    @Test("Test None Yet And None Any More Are Told Apart")
    func testNone() async {
        let presenter = makePresenter()
        await presenter.onConnectPressed()
        await presenter.read()
        #expect(presenter.stage == .none)

        interactor.activities = [activity(at: date(8))]
        await presenter.read()
        #expect(presenter.stage == .list)

        interactor.activities = []
        await presenter.read()
        #expect(presenter.stage == .stopped)
        #expect(makePresenter().lastSeenWords != nil)
    }

    @Test("Test A Read That Fails Keeps What Was There")
    func testFailure() async {
        let presenter = makePresenter()
        await presenter.onConnectPressed()
        interactor.readError = URLError(.unknown)
        await presenter.read()
        #expect(presenter.stage == .failed)

        interactor.readError = nil
        interactor.activities = [activity(at: date(8))]
        await presenter.read()
        interactor.readError = URLError(.unknown)
        await presenter.read()
        #expect(presenter.stage == .list)
    }

    // MARK: - Words

    @Test("Test The Details, In The Person's Own Units")
    func testWords() {
        var run = activity(at: date(8))
        run.climbedMeters = 45
        run.heartRate = 150.6
        let presenter = makePresenter()
        #expect(presenter.title(run) == "Morning Run")
        #expect(presenter.detail(run) == "33 minutes, 45 m up, heart rate 151")
        let swim = activity(.swim, at: date(7), minutes: 41, meters: 1_850)
        #expect(presenter.title(swim) == "Morning Swim")
        #expect(presenter.figure(swim) == "1,850 m")

        interactor.currentUser = UserModel(userId: "me", submittedDistanceUnitPreference: .miles)
        #expect(presenter.detail(run) == "33 minutes, 148 ft up, heart rate 151")
        #expect(presenter.figure(run) == "3.9 mi")
        #expect(presenter.figure(activity(.lift, at: date(18), minutes: 51, meters: nil)) == "51 minutes")
        #expect(presenter.title(activity(.ride, at: date(18))) == "Evening Ride")
    }
}
