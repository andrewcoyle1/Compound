//
//  WidgetSnapshotTests.swift
//  CompoundUnitTests
//
//  The home-screen widgets' data: the snapshot's round trip through the App Group, the timeline
//  the provider hands WidgetKit, what the app builds from its managers, and the widget's link.
//

import Foundation
import SwiftUI
import Testing
@testable import Compound

@MainActor
struct WidgetSnapshotTests {

    private static var calendar: Calendar {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(identifier: "UTC")!
        calendar.firstWeekday = 2
        return calendar
    }

    /// Wednesday 23 September 2026, 10:00 UTC.
    private static let wednesday = Date(timeIntervalSince1970: 1_790_157_600)
    /// Sunday 27 September 2026, 10:00 UTC — the last day of a Monday-first week.
    private static let sunday = Date(timeIntervalSince1970: 1_790_503_200)

    private func snapshot(at now: Date) -> WidgetSnapshot {
        WidgetSnapshot(
            todaysWorkout: .init(name: "Push Day", exerciseCount: 5, isRestDay: false, isCompleted: false),
            day: Self.calendar.startOfDay(for: now),
            currentStreak: 4,
            sessionsThisWeek: 2,
            weeklyGoal: 3,
            updatedAt: now
        )
    }

    @Test("Test The Snapshot Survives An Encode Decode Round Trip")
    func testTheSnapshotSurvivesAnEncodeDecodeRoundTrip() throws {
        let original = snapshot(at: Self.wednesday)
        let decoded = try JSONDecoder().decode(WidgetSnapshot.self, from: JSONEncoder().encode(original))
        #expect(decoded == original)
    }

    @Test("Test The Store Reads Back What It Wrote")
    func testTheStoreReadsBackWhatItWrote() throws {
        let suite = "WidgetSnapshotTests-\(UUID().uuidString)"
        let defaults = try #require(UserDefaults(suiteName: suite))
        defer { defaults.removePersistentDomain(forName: suite) }

        #expect(WidgetSnapshotStore.read(from: defaults) == nil)
        WidgetSnapshotStore.write(snapshot(at: Self.wednesday), to: defaults)
        #expect(WidgetSnapshotStore.read(from: defaults) == snapshot(at: Self.wednesday))
    }

    @Test("Test The Timeline Has An Entry Now And One At Midnight")
    func testTheTimelineHasAnEntryNowAndOneAtMidnight() throws {
        let entries = WidgetSnapshotTimeline.entries(snapshot: snapshot(at: Self.wednesday), now: Self.wednesday, calendar: Self.calendar)

        #expect(entries.map(\.date) == [
            Self.wednesday,
            try #require(Self.calendar.date(byAdding: .hour, value: 14, to: Self.wednesday))
        ])
        #expect(entries.map(\.snapshot) == [snapshot(at: Self.wednesday), snapshot(at: Self.wednesday)])
    }

    @Test("Test The Timeline Falls Back To An Empty Snapshot")
    func testTheTimelineFallsBackToAnEmptySnapshot() throws {
        let entry = try #require(WidgetSnapshotTimeline.entries(snapshot: nil, now: Self.wednesday, calendar: Self.calendar).first)
        #expect(entry.snapshot == .empty(now: Self.wednesday))
        #expect(entry.snapshot.todaysWorkout == nil)
        #expect(entry.snapshot.currentStreak == 0)
    }

    /// The midnight entry moves on to the upcoming workout; within the week it keeps the count.
    @Test("Test The Midnight Entry Shows The Upcoming Workout And Keeps The Week")
    func testTheMidnightEntryShowsTheUpcomingWorkoutAndKeepsTheWeek() throws {
        var written = snapshot(at: Self.wednesday)
        written.upcomingWorkout = .init(name: "Pull Day", exerciseCount: 4, isRestDay: false, isCompleted: false)
        let entries = WidgetSnapshotTimeline.entries(snapshot: written, now: Self.wednesday, calendar: Self.calendar)
        let now = entries[0], midnight = entries[1]

        #expect(now.snapshot.todaysWorkout(on: now.date, calendar: Self.calendar)?.name == "Push Day")
        #expect(midnight.snapshot.todaysWorkout(on: midnight.date, calendar: Self.calendar)?.name == "Pull Day")
        #expect(midnight.snapshot.sessionsThisWeek(on: midnight.date, calendar: Self.calendar) == 2)
    }

    @Test("Test A Snapshot Written Before Upcoming Existed Still Decodes")
    func testASnapshotWrittenBeforeUpcomingExistedStillDecodes() throws {
        let old = #"{"day":0,"currentStreak":3,"sessionsThisWeek":1,"weeklyGoal":3,"updatedAt":0}"#
        let decoded = try JSONDecoder().decode(WidgetSnapshot.self, from: Data(old.utf8))
        #expect(decoded.upcomingWorkout == nil)
        #expect(decoded.currentStreak == 3)
    }

    @Test("Test Clearing Removes The Snapshot")
    func testClearingRemovesTheSnapshot() throws {
        let suite = "WidgetSnapshotTests-\(UUID().uuidString)"
        let defaults = try #require(UserDefaults(suiteName: suite))
        defer { defaults.removePersistentDomain(forName: suite) }

        WidgetSnapshotStore.write(snapshot(at: Self.wednesday), to: defaults)
        WidgetSnapshotStore.clear(from: defaults)
        #expect(WidgetSnapshotStore.read(from: defaults) == nil)
    }

    @Test("Test A New Week Empties The Ring")
    func testANewWeekEmptiesTheRing() {
        let entries = WidgetSnapshotTimeline.entries(snapshot: snapshot(at: Self.sunday), now: Self.sunday, calendar: Self.calendar)

        #expect(entries[0].snapshot.sessionsThisWeek(on: entries[0].date, calendar: Self.calendar) == 2)
        #expect(entries[1].snapshot.sessionsThisWeek(on: entries[1].date, calendar: Self.calendar) == 0)
        #expect(entries[1].snapshot.weeklyProgress(on: entries[1].date, calendar: Self.calendar) == 0)
    }

    @Test("Test The Ring Never Passes Full")
    func testTheRingNeverPassesFull() {
        var over = snapshot(at: Self.wednesday)
        over.sessionsThisWeek = 7
        #expect(over.weeklyProgress(on: Self.wednesday, calendar: Self.calendar) == 1)
    }

    // MARK: - Built from the app's data

    private func mesocycle(template: WorkoutTemplateModel) -> Mesocycle {
        Mesocycle(id: "program-1", authorId: "user-1", name: "Block", icon: "dumbbell", colour: "#FF0000", workoutTemplates: [template])
    }

    @Test("Test The App Builds Today's Workout And The Week From Its Sessions")
    func testTheAppBuildsTodaysWorkoutAndTheWeekFromItsSessions() throws {
        let template = WorkoutTemplateModel.mock
        try #require(!template.exercises.isEmpty)
        let finished = WorkoutSessionModel(
            authorId: "user-1",
            name: template.name,
            workoutTemplateId: template.id,
            mesocycleId: "program-1",
            dateCreated: Self.wednesday,
            endedAt: Self.wednesday,
            exercises: []
        )
        let someoneElse = WorkoutSessionModel(authorId: "user-2", name: "Legs", dateCreated: Self.wednesday, endedAt: Self.wednesday, exercises: [])

        let built = WidgetSnapshot.make(
            userId: "user-1",
            run: MesocycleSchedule.Run(mesocycle: mesocycle(template: template), startedAt: .distantPast),
            sessions: [finished, someoneElse],
            weeklyGoal: 4,
            now: Self.wednesday,
            calendar: Self.calendar
        )

        #expect(built.todaysWorkout?.name == template.name)
        #expect(built.todaysWorkout?.exerciseCount == template.exercises.count)
        #expect(built.todaysWorkout?.isRestDay == false)
        #expect(built.todaysWorkout?.isCompleted == true)
        // A one-day mesocycle comes round again tomorrow, not yet done.
        #expect(built.upcomingWorkout?.name == template.name)
        #expect(built.upcomingWorkout?.isCompleted == false)
        #expect(built.day == Self.calendar.startOfDay(for: Self.wednesday))
        // One session against a goal of four: no week met, so no streak yet.
        #expect(built.currentStreak == 0)
        #expect(built.sessionsThisWeek == 1)
        #expect(built.weeklyGoal == 4)
    }

    @Test("Test No Program Means No Workout Today")
    func testNoMesocycleMeansNoWorkoutToday() {
        let built = WidgetSnapshot.make(userId: "user-1", run: nil, sessions: [], weeklyGoal: 3, now: Self.wednesday, calendar: Self.calendar)
        #expect(built.todaysWorkout == nil)
        #expect(built.currentStreak == 0)
        #expect(built.sessionsThisWeek == 0)
    }

    // MARK: - What the wide widget adds

    private func plan(sets: Int, images: [String], deload: DeloadType = .none) -> Mesocycle {
        let exercises = images.map { image in
            var exercise = ExerciseModel.mock
            exercise.imageURL = image
            return WorkoutTemplateExercise(
                exercise: exercise,
                setTargets: (1...sets).map { SetTarget.standard(setNumber: $0) },
                setRestTimers: false
            )
        }
        var plan = mesocycle(template: WorkoutTemplateModel(id: "pull", authorId: "user-1", name: "Pull Day A", exercises: exercises))
        plan.deload = deload
        return plan
    }

    private func workout(_ plan: Mesocycle, lighterAsk: LighterAsk? = nil) -> WidgetSnapshot.TodaysWorkout? {
        WidgetSnapshot.make(
            userId: "user-1",
            run: MesocycleSchedule.Run(mesocycle: plan, startedAt: .distantPast),
            sessions: [],
            weeklyGoal: 3,
            lighterAsk: lighterAsk,
            now: Self.wednesday,
            calendar: Self.calendar
        ).todaysWorkout
    }

    @Test("Test The Workout Carries Its Sets, Minutes And Pictures")
    func testTheWorkoutCarriesItsSetsMinutesAndPictures() {
        let built = workout(plan(sets: 3, images: ["TBarRow", "https://example.com/mine.jpg", "", "Pullup", "Curl", "Shrug", "Row"]))

        #expect(built?.setCount == 21)
        // Never done before, so 21 sets at two and a half minutes, to the nearest five.
        #expect(built?.minutes == 55)
        // Only the app's own pictures, and no more than the widget draws.
        // The one that names none takes the picture of its exercise.
        #expect(built?.imageNames == ["TBarRow", "BarbellBenchPress", "Pullup", "Curl"])
    }

    @Test("Test A Deload Counts The Sets It Keeps")
    func testADeloadCountsTheSetsItKeeps() {
        let built = workout(plan(sets: 4, images: ["TBarRow", "Pullup"], deload: .start))
        #expect(built?.setCount == 4)
        #expect(built?.minutes == 10)
    }

    private func ask(_ plan: Mesocycle) -> LighterAsk {
        LighterAsk(day: Self.wednesday, mesocycleId: plan.id, round: 1, templateId: "pull")
    }

    @Test("A workout made lighter counts the sets it keeps, and starts that way")
    func lighter() async throws {
        let plan = plan(sets: 4, images: ["TBarRow", "Pullup"])
        #expect(workout(plan, lighterAsk: ask(plan))?.setCount == 4)

        let starter = StarterDouble(plan: plan)
        starter.lighterAsk = ask(plan)
        starter.sessionAfterStart = WorkoutSessionModel(authorId: "user-1", name: "Pull", dateCreated: Self.wednesday, exercises: [])
        #expect(try await starter.startTodaysWorkout(now: Self.wednesday))
        #expect(starter.activeSession?.isDeload == true)
    }

    @Test("Test A Workout Written Before The Sets Were Counted Still Decodes")
    func testAWorkoutWrittenBeforeTheSetsWereCountedStillDecodes() throws {
        let old = #"{"name":"Push Day","exerciseCount":5,"isRestDay":false,"isCompleted":false}"#
        let decoded = try JSONDecoder().decode(WidgetSnapshot.TodaysWorkout.self, from: Data(old.utf8))
        #expect(decoded.setCount == nil)
        #expect(decoded.imageNames == nil)
    }

    // MARK: - The widget's Start button

    @Test("Test The Start Link Parses As Starting The Workout")
    func testTheStartLinkParsesAsStartingTheWorkout() {
        #expect(DeepLink(url: WidgetSnapshotStore.startURL) == .startWorkout)
    }

    @Test("Test Start Begins Today's Workout And Opens The Tracker")
    func testStartBeginsTodaysWorkoutAndOpensTheTracker() async {
        let interactor = TabBarInteractorDouble()
        interactor.hasWorkoutToStart = true
        let router = TabBarRouterDouble()
        let presenter = TabBarPresenter(interactor: interactor, router: router)

        presenter.onOpenURL(WidgetSnapshotStore.startURL)

        #expect(await TestManagers.eventually { router.trackerShown == 1 })
        #expect(interactor.startCount == 1)
        #expect(interactor.trackedEventNames == ["TabBarView_DeepLink_StartWorkout"])
    }

    @Test("Test Start Opens A Workout Under Way Instead Of Another")
    func testStartOpensAWorkoutUnderWayInsteadOfAnother() {
        let interactor = TabBarInteractorDouble()
        interactor.activeSession = WorkoutSessionModel(authorId: "user-1", name: "Push", dateCreated: Self.wednesday, exercises: [])
        let router = TabBarRouterDouble()

        TabBarPresenter(interactor: interactor, router: router).onOpenURL(WidgetSnapshotStore.startURL)

        #expect(router.trackerShown == 1)
        #expect(interactor.startCount == 0)
    }

    @Test("Test Start Lands On Today With Nothing To Begin")
    func testStartLandsOnTodayWithNothingToBegin() async {
        let interactor = TabBarInteractorDouble()
        let router = TabBarRouterDouble()
        let presenter = TabBarPresenter(interactor: interactor, router: router)
        presenter.selectedTab = .nutrition

        presenter.onOpenURL(WidgetSnapshotStore.startURL)

        #expect(await TestManagers.eventually { interactor.startCount == 1 })
        #expect(presenter.selectedTab == .today)
        #expect(router.trackerShown == 0)
    }

    @Test("Test Starting Takes The Plan's Microcycle")
    func testStartingTakesThePlansMicrocycle() async throws {
        let starter = StarterDouble(plan: plan(sets: 4, images: ["TBarRow"]))

        #expect(try await starter.startTodaysWorkout(now: Self.wednesday))
        #expect(starter.started == ["pull in program-1, microcycle 1"])
    }

    @Test("Test Nothing Starts On A Rest Day Or Over A Workout Under Way")
    func testNothingStartsOnARestDayOrOverAWorkoutUnderWay() async throws {
        let resting = StarterDouble(plan: mesocycle(template: WorkoutTemplateModel(id: "rest", authorId: "user-1", name: "Rest", exercises: [])))
        #expect(try await resting.startTodaysWorkout(now: Self.wednesday) == false)

        let busy = StarterDouble(plan: plan(sets: 4, images: ["TBarRow"]))
        busy.activeSession = WorkoutSessionModel(authorId: "user-1", name: "Push", dateCreated: Self.wednesday, exercises: [])
        #expect(try await busy.startTodaysWorkout(now: Self.wednesday) == false)
        #expect(busy.started.isEmpty)
    }

    private final class StarterDouble: WidgetStartInteractor {
        var activeSession: WorkoutSessionModel?
        var activeMesocycleRun: MesocycleSchedule.Run?
        var workoutSessions: [WorkoutSessionModel] = []
        private(set) var started: [String] = []
        var lighterAsk: LighterAsk?
        var sessionAfterStart: WorkoutSessionModel?

        init(plan: Mesocycle) {
            activeMesocycleRun = MesocycleSchedule.Run(mesocycle: plan, startedAt: .distantPast)
        }

        func startWorkout(for template: WorkoutTemplateModel, in mesocycleId: String?, microcycleIndex: Int?) async throws {
            started.append("\(template.id) in \(mesocycleId ?? "none"), microcycle \(microcycleIndex ?? 0)")
            activeSession = sessionAfterStart
        }

        func updateActiveSession(_ session: WorkoutSessionModel) throws { activeSession = session }
    }

    // MARK: - The widget's link

    @Test("Test The Widget Link Parses As The Workout Destination")
    func testTheWidgetLinkParsesAsTheWorkoutDestination() {
        #expect(DeepLink(url: WidgetSnapshotStore.workoutURL) == .workout)
    }

    @Test("Test The Workout Link Opens The Tracker When A Session Is Under Way")
    func testTheWorkoutLinkOpensTheTrackerWhenASessionIsUnderWay() {
        let interactor = TabBarInteractorDouble()
        interactor.activeSession = WorkoutSessionModel(authorId: "user-1", name: "Push", dateCreated: Self.wednesday, exercises: [])
        let router = TabBarRouterDouble()
        let presenter = TabBarPresenter(interactor: interactor, router: router)
        presenter.selectedTab = .nutrition

        presenter.onOpenURL(WidgetSnapshotStore.workoutURL)

        #expect(router.trackerShown == 1)
        #expect(presenter.selectedTab == .nutrition)
        #expect(interactor.trackedEventNames == ["TabBarView_DeepLink_Workout"])
    }

    @Test("Test The Workout Link Lands On Today With Nothing Under Way")
    func testTheWorkoutLinkLandsOnTodayWithNothingUnderWay() {
        let router = TabBarRouterDouble()
        let presenter = TabBarPresenter(interactor: TabBarInteractorDouble(), router: router)
        presenter.selectedTab = .nutrition

        presenter.onOpenURL(WidgetSnapshotStore.workoutURL)

        #expect(router.trackerShown == 0)
        #expect(presenter.selectedTab == .today)
    }

    @Test("Test The What's Next Links Open The Weigh In And The Meal Logger")
    func testTheWhatsNextLinksOpenTheWeighInAndTheMealLogger() {
        let router = TabBarRouterDouble()
        let presenter = TabBarPresenter(interactor: TabBarInteractorDouble(), router: router)
        presenter.selectedTab = .social

        presenter.onOpenURL(DaySnapshotStore.logWeightURL)
        #expect(router.logWeightShown == 1)
        #expect(presenter.selectedTab == .today)

        for url in [DaySnapshotStore.logMealURL, DaySnapshotStore.photoMealURL, DaySnapshotStore.scanMealURL, DaySnapshotStore.searchMealURL] {
            presenter.onOpenURL(url)
        }
        #expect(router.mealsStarted.map(\.opensOn) == [nil, .photo, .barcode, .search])
    }

    @Test("Test The What's Next Links Survive Being Posted", arguments: [
        DeepLink.logWeight, .logMeal(nil), .logMeal(.photo), .logMeal(.barcode), .logMeal(.search)
    ])
    func testTheWhatsNextLinksSurviveBeingPosted(link: DeepLink) async {
        var received: DeepLink?
        let observer = NotificationCenter.default.addObserver(forName: Constants.selectTab, object: nil, queue: nil) { note in
            let posted = note.userInfo.flatMap(DeepLink.init(pushUserInfo:))
            MainActor.assumeIsolated { if posted == link { received = posted } }
        }
        defer { NotificationCenter.default.removeObserver(observer) }

        link.post()

        #expect(received == link)
    }

    private final class TabBarInteractorDouble: SpyGlobalInteractor, TabBarInteractor {
        func consumePendingDeepLink() -> DeepLink? { nil }
        var hasWorkoutToStart = false
        private(set) var startCount = 0
        func startTodaysWorkout(isShort: Bool) async throws -> Bool {
            startCount += 1
            return hasWorkoutToStart
        }
        var activeSession: WorkoutSessionModel?
        var draftMeal: MealLogModel?
        var activityNotifications: [ActivityNotificationModel] = []
        var incomingFollowRequests: [FollowRequestModel] = []
        var userId: String? = "user-1"
        func deleteDraftMeal() throws { draftMeal = nil }
    }

    private final class TabBarRouterDouble: TabBarRouter {
        let router: AnyRouter = TestRouting.anyRouter
        private(set) var trackerShown = 0

        func showWorkoutTrackerView() { trackerShown += 1 }
        private(set) var logWeightShown = 0
        private(set) var mealsStarted: [AddMealDelegate] = []
        func showLogWeightView() { logWeightShown += 1 }
        func showAddMealView(delegate: AddMealDelegate) { mealsStarted.append(delegate) }
        func showAlert(error: Error) { }
        func showAlert(title: String, subtitle: String?, buttons: (@Sendable () -> AnyView)?) { }
        func showSimpleAlert(title: String, subtitle: String?) { }
    }
}
