//
//  TrainingHomePresenterTests.swift
//  CompoundUnitTests
//
//  Created by Andrew Coyle on 21/09/2026.
//

import Testing
import Foundation
import SwiftUI
@testable import Compound

enum TrainingTabTestError: Error { case failed }

/// A fixed Wednesday in March, deliberately not today: anything that reaches for the current date
/// instead of the day it was handed then fails rather than passing by coincidence.
@MainActor
enum TrainingTabFixture {
    static let calendar = Calendar.current

    static func date(month: Int = 3, day: Int, hour: Int = 9, minute: Int = 0) -> Date {
        calendar.date(from: DateComponents(year: 2026, month: month, day: day, hour: hour, minute: minute)) ?? .distantPast
    }

    static func exercise(_ name: String, muscles: [Muscles: MuscleTargetType] = [:]) -> ExerciseModel {
        ExerciseModel(
            id: name.lowercased(),
            authorId: "author-1",
            name: name,
            trackableMetrics: [.reps],
            type: nil,
            laterality: nil,
            muscleGroups: muscles,
            isBodyweight: false,
            rangeOfMotion: 0,
            stability: 0,
            bodyWeightContribution: 0,
            alternateNames: []
        )
    }

    static func template(_ name: String) -> WorkoutTemplateModel {
        WorkoutTemplateModel(id: name.lowercased(), authorId: "author-1", name: name)
    }

    static func mesocycle(_ name: String, id: String) -> Mesocycle {
        Mesocycle(id: id, authorId: "author-1", name: name, icon: "dumbbell", colour: "#FF0000")
    }

    /// A finished session unless `endedAt` is cleared — most screens here only count finished work.
    static func session(
        id: String,
        name: String = "Upper",
        on date: Date,
        finished: Bool = true,
        isRestDay: Bool = false,
        mesocycleId: String? = nil
    ) -> WorkoutSessionModel {
        WorkoutSessionModel(
            id: id,
            authorId: "author-1",
            name: name,
            mesocycleId: mesocycleId,
            dateCreated: date,
            endedAt: finished ? date.addingTimeInterval(3600) : nil,
            exercises: [],
            isRestDay: isRestDay
        )
    }
}

// MARK: - Training tab root

/// The Training tab's root: without a plan, the workouts done lately; the shortcut into an empty
/// workout; and the doors to the program, workout and history libraries.
///
/// `showAlert(...)`, `showSimpleAlert(...)` and `dismissScreen()` come from a `GlobalRouter`
/// protocol extension, so a double can never see them. Where the screen's answer is an alert, these
/// tests assert that nothing else happened instead.
@MainActor
struct TrainingHomePresenterTests {

    /// Internal rather than private so `TrainingSearchTests` can share the doubles.
    final class Interactor: SpyGlobalInteractor, TrainingInteractor {
        var currentUser: UserModel?
        var userImageUrl: String?
        var activeMesocycle: Mesocycle?
        var endedBlock: EndedBlock?
        var pausedPlan: PausedPlan?
        var undoneBlock: UndoneBlock?
        private(set) var carriedOn = 0
        func carryOn(_ paused: PausedPlan) async throws { carriedOn += 1 }
        var activeSession: WorkoutSessionModel?
        var workoutSessions: [WorkoutSessionModel] = []
        var allExercises: [ExerciseModel] = []
        var allWorkoutTemplates: [WorkoutTemplateModel] = []
        var startWorkoutError: Error?
        private(set) var startedTemplateNames: [String] = []
        private(set) var blankWorkoutStarts = 0
        private(set) var didDeleteActiveSession = false

        func getAuthId() throws -> String { "author-1" }

        func getWorkoutTemplate(id: String) async throws -> WorkoutTemplateModel {
            TrainingTabFixture.template(id)
        }

        func updateActiveSession(_ session: WorkoutSessionModel) throws { activeSession = session }

        func saveWorkoutSession(_ session: WorkoutSessionModel) async throws { }

        func startWorkout(for template: WorkoutTemplateModel, in mesocycleId: String?) async throws {
            if let startWorkoutError { throw startWorkoutError }
            startedTemplateNames.append(template.name)
        }

        func startBlankWorkout() async throws {
            if let startWorkoutError { throw startWorkoutError }
            blankWorkoutStarts += 1
        }

        func deleteActiveSession() throws {
            didDeleteActiveSession = true
            activeSession = nil
        }

        func getPreference(templateId: String) -> ExerciseUnitPreference {
            ExerciseUnitPreference(exerciseModelId: templateId)
        }
    }

    /// `showDevSettingsView()` is declared unguarded: the protocol wraps it in `#if DEV || MOCK`
    /// but the test target builds without those flags.
    final class Router: TrainingRouter {
        let router: AnyRouter = TestRouting.anyRouter
        private(set) var shown: [String] = []
        private(set) var alertTitles: [String] = []

        func showAlert(title: String, subtitle: String?, buttons: (@Sendable () -> AnyView)?) {
            alertTitles.append(title)
        }
        func showConfirmationDialog(title: String, subtitle: String?, buttons: (@Sendable () -> AnyView)?) {
            alertTitles.append(title)
        }
        private(set) var sessionDetailDelegates: [WorkoutSessionDetailDelegate] = []
        private(set) var createWorkoutDelegates: [CreateWorkoutDelegate] = []

        func showDevSettingsView() { shown.append("devSettings") }
        func showMesocycleLibraryView() { shown.append("programLibrary") }
        func showBlockEndView() { shown.append("blockEnd") }
        func showPlanStopView(delegate: PlanStopDelegate) { shown.append("stop-\(delegate.reason.rawValue)") }
        func showUndoneBlockView() { shown.append("undone") }
        func showMacrocycleDetailView(delegate: MacrocycleDetailDelegate) { shown.append("macrocycleDetail") }
        func showWorkoutsView(delegate: WorkoutsDelegate) { shown.append("workouts") }
        func showWorkoutHistoryView() { shown.append("history") }
        func showExercisesView() { shown.append("exercises") }
        func showExerciseDetailView(templateId: String, name: String, delegate: ExerciseDetailDelegate, themeColor: Color?) {
            shown.append("exerciseDetail:\(templateId)")
        }
        func showWorkoutTemplateDetailView(delegate: WorkoutTemplateDetailDelegate) { shown.append("templateDetail") }
        func showWorkoutTrackerView() { shown.append("tracker") }
        func showCreateExerciseView() { shown.append("createExercise") }
        func showProfileViewZoom(transitionId: String?, namespace: Namespace.ID) { shown.append("profile") }

        func showWorkoutSessionDetailView(delegate: WorkoutSessionDetailDelegate) {
            shown.append("sessionDetail")
            sessionDetailDelegates.append(delegate)
        }

        func showCreateMesocycleView(delegate: CreateMesocycleDelegate) { shown.append("createProgram") }

        func showCreateWorkoutView(delegate: CreateWorkoutDelegate) {
            shown.append("createWorkout")
            createWorkoutDelegates.append(delegate)
        }
    }

    private struct Screen {
        let presenter: TrainingPresenter
        let interactor: Interactor
        let router: Router
    }

    private func makeScreen(sessions: [WorkoutSessionModel] = [], active: WorkoutSessionModel? = nil) -> Screen {
        let interactor = Interactor()
        interactor.workoutSessions = sessions
        interactor.activeSession = active
        let router = Router()
        return Screen(
            presenter: TrainingPresenter(interactor: interactor, router: router),
            interactor: interactor,
            router: router
        )
    }

    // MARK: - Tapping a day

    @Test("Test Tapping A Day With One Workout Opens It")
    func testTappingADayWithOneWorkoutOpensIt() {
        let day = TrainingTabFixture.date(day: 11)
        let screen = makeScreen(sessions: [TrainingTabFixture.session(id: "s1", name: "Push", on: day)])

        screen.presenter.onDatePressed(date: day)

        #expect(screen.router.shown == ["sessionDetail"])
        #expect(screen.router.sessionDetailDelegates.first?.initialSession.id == "s1")
        // Browsing from the tab pushes the session; it used to open as a sheet.
        #expect(screen.router.sessionDetailDelegates.first?.isWorkoutSummary == false)
        #expect(screen.interactor.trackedEventNames == [
            "TrainingView_OpenCompletedSession_Start",
            "TrainingView_OpenCompletedSession_Success"
        ])
    }

    /// The day tapped is the day opened. A session on a different date must not answer for it.
    @Test("Test Tapping An Empty Day Opens Nothing")
    func testTappingAnEmptyDayOpensNothing() {
        let screen = makeScreen(sessions: [
            TrainingTabFixture.session(id: "s1", on: TrainingTabFixture.date(day: 11))
        ])

        screen.presenter.onDatePressed(date: TrainingTabFixture.date(day: 12))

        #expect(screen.router.shown.isEmpty)
        #expect(screen.interactor.trackedEventNames.isEmpty)
    }

    /// Two workouts on the day means a choice, so nothing opens until the user picks one. The
    /// picker is a `GlobalRouter` alert, so the assertion is that no screen was pushed.
    @Test("Test Tapping A Day With Two Workouts Opens Neither")
    func testTappingADayWithTwoWorkoutsOpensNeither() {
        let day = TrainingTabFixture.date(day: 11)
        let screen = makeScreen(sessions: [
            TrainingTabFixture.session(id: "s1", on: day, finished: true),
            TrainingTabFixture.session(id: "s2", on: TrainingTabFixture.date(day: 11, hour: 18))
        ])

        screen.presenter.onDatePressed(date: day)

        #expect(screen.router.shown.isEmpty)
        #expect(screen.interactor.trackedEventNames.isEmpty)
    }

    @Test("Test Tapping A Day Whose Workout Is Unfinished Opens Nothing")
    func testTappingADayWhoseWorkoutIsUnfinishedOpensNothing() {
        let day = TrainingTabFixture.date(day: 11)
        let screen = makeScreen(sessions: [TrainingTabFixture.session(id: "s1", on: day, finished: false)])

        screen.presenter.onDatePressed(date: day)

        #expect(screen.router.shown.isEmpty)
    }

    // MARK: - Starting an empty workout

    /// "Start Empty Workout" used to run the template wizard and save a template. It now starts a
    /// blank session and opens the tracker, which adds exercises as it goes.
    @Test("Test Starting An Empty Workout Opens The Tracker On A Blank Session")
    func testStartingAnEmptyWorkoutOpensTheTrackerOnABlankSession() async {
        let screen = makeScreen()

        screen.presenter.onStartEmptyWorkoutPressed()

        #expect(await TestManagers.eventually { screen.router.shown == ["tracker"] })
        #expect(screen.interactor.blankWorkoutStarts == 1)
        #expect(screen.interactor.startedTemplateNames.isEmpty)
    }

    /// With a workout already running, starting another asks what to do with the live one rather
    /// than silently replacing it — so nothing is started and the tracker does not open.
    @Test("Test Starting While One Is Running Asks First")
    func testStartingWhileOneIsRunningAsksFirst() async {
        let live = TrainingTabFixture.session(id: "live", on: TrainingTabFixture.date(day: 11), finished: false)
        let screen = makeScreen(active: live)

        screen.presenter.onStartEmptyWorkoutPressed()
        try? await Task.sleep(for: .milliseconds(150))

        #expect(screen.router.alertTitles == ["Active Workout"])
        #expect(screen.interactor.blankWorkoutStarts == 0)
        #expect(screen.router.shown.isEmpty)
        #expect(!screen.interactor.didDeleteActiveSession)
    }

    /// A workout that cannot be started leaves the user where they were with an explanation rather
    /// than pushing them into an empty tracker.
    @Test("Test A Workout That Fails To Start Does Not Open The Tracker")
    func testAWorkoutThatFailsToStartDoesNotOpenTheTracker() async {
        let screen = makeScreen()
        screen.interactor.startWorkoutError = TrainingTabTestError.failed

        screen.presenter.onStartEmptyWorkoutPressed()
        try? await Task.sleep(for: .milliseconds(150))

        #expect(!screen.router.shown.contains("tracker"))
    }

    // MARK: - The add menu and the libraries

    /// The + button is a menu now, not a sheet: each item opens its builder straight away. It used
    /// to open an Add Training sheet first, which this test asserted as a leading "addTraining".
    @Test("Test The Add Menu Offers A Program A Workout And An Exercise")
    func testTheAddMenuOffersAMesocycleAWorkoutAndAnExercise() {
        let screen = makeScreen()

        screen.presenter.onNewMesocyclePressed()
        screen.presenter.onNewWorkoutPressed()
        screen.presenter.onNewExercisePressed()

        #expect(screen.router.shown == ["createProgram", "createWorkout", "createExercise"])
    }

    @Test("Test Each Library Door Opens Its Own Screen")
    func testEachLibraryDoorOpensItsOwnScreen() {
        let screen = makeScreen()

        screen.presenter.onMesocycleLibraryView()
        screen.presenter.onChooseMesocyclePressed()
        screen.presenter.onWorkoutLibraryPressed()
        screen.presenter.onWorkoutHistoryPressed()
        screen.presenter.onExerciseLibraryPressed()

        #expect(screen.router.shown == ["programLibrary", "programLibrary", "workouts", "history", "exercises"])
    }

    @Test("Test Appearing And Leaving Are Both Tracked")
    func testAppearingAndLeavingAreBothTracked() {
        let screen = makeScreen()

        screen.presenter.onViewAppear(delegate: TrainingDelegate())
        screen.presenter.onViewDisappear(delegate: TrainingDelegate())

        #expect(screen.interactor.trackedScreenEventNames == ["TrainingView_Appear"])
        #expect(screen.interactor.trackedEventNames == ["TrainingView_Disappear"])
    }
}

// MARK: - Without a plan

extension TrainingHomePresenterTests {

    private static let now = TrainingTabFixture.date(day: 11, hour: 18)

    private func done(_ name: String, day: Int, month: Int = 3, isRestDay: Bool = false) -> WorkoutSessionModel {
        let date = TrainingTabFixture.date(month: month, day: day)
        return WorkoutSessionModel(
            id: "\(name)-\(month)-\(day)", authorId: "author-1", name: name, workoutTemplateId: name.lowercased(),
            dateCreated: date, endedAt: date.addingTimeInterval(3600), exercises: [], isRestDay: isRestDay
        )
    }

    private func freeScreen(_ sessions: [WorkoutSessionModel]) -> (presenter: TrainingPresenter, router: Router) {
        let interactor = Interactor()
        interactor.workoutSessions = sessions
        interactor.allWorkoutTemplates = ["Push", "Pull", "Legs"].map(TrainingTabFixture.template)
        let router = Router()
        return (TrainingPresenter(interactor: interactor, router: router), router)
    }

    /// The workout left longest is the one whose turn it is, and each shows once however often it was done.
    @Test("Test The Workout Left Longest Comes First")
    func testTheWorkoutLeftLongestComesFirst() {
        let screen = freeScreen([done("Push", day: 2), done("Pull", day: 9), done("Legs", day: 10), done("Push", day: 11)])

        let recent = screen.presenter.recentWorkouts(now: Self.now)

        #expect(recent.map(\.id) == ["pull", "legs", "push"])
        #expect(recent.map(\.daysAgo) == [2, 1, 0])
        #expect(screen.presenter.picked(in: recent)?.id == "pull")
    }

    /// Four weeks back still counts, a day more does not. A rest day or a workout since deleted never does.
    @Test("Test Only Workouts Of The Last Four Weeks Are In The Rotation")
    func testOnlyWorkoutsOfTheLastFourWeeksAreInTheRotation() {
        let screen = freeScreen([
            done("Push", day: 11, month: 2), done("Pull", day: 10, month: 2), done("Legs", day: 10, isRestDay: true), done("Gone", day: 10)
        ])

        #expect(screen.presenter.recentWorkouts(now: Self.now).map(\.id) == ["push"])
    }

    @Test("Test Tapping A Small Workout Makes It The Big One")
    func testTappingASmallWorkoutMakesItTheBigOne() throws {
        let screen = freeScreen([done("Push", day: 9), done("Pull", day: 10)])
        let recent = screen.presenter.recentWorkouts(now: Self.now)

        screen.presenter.onWorkoutPicked(try #require(recent.last))

        #expect(screen.presenter.picked(in: recent)?.id == "pull")
        #expect(screen.router.shown.isEmpty)
    }

    /// Seven days ending today. A rest day leaves its ring open.
    @Test("Test The Last Seven Days End Today And Skip Rest Days")
    func testTheLastSevenDaysEndTodayAndSkipRestDays() {
        let screen = freeScreen([done("Push", day: 4), done("Pull", day: 5), done("Legs", day: 11), done("Push", day: 10, isRestDay: true)])

        let days = screen.presenter.lastSevenDays(now: Self.now)

        #expect(days.count == 7)
        #expect(days.last?.id == TrainingTabFixture.calendar.startOfDay(for: Self.now))
        #expect(days.map(\.fraction) == [1, 0, 0, 0, 0, 0, 1])
    }

    @Test("Test How Long Ago Reads In Words")
    func testHowLongAgoReadsInWords() {
        #expect([0, 1, 5].map(TrainingPresenter.ago) == ["Today", "Yesterday", "5 days ago"])
    }
}

// MARK: - Workout template detail

/// One saved workout: starting it, editing it and deleting it.
@MainActor
struct TrainingTemplateDetailPresenterTests {

    final class Interactor: SpyGlobalInteractor, WorkoutTemplateDetailInteractor {
        var workoutSessions: [WorkoutSessionModel] = []
        /// What the tracker would start; nil fails.
        var planned: WorkoutSessionModel?

        func plannedSession(for template: WorkoutTemplateModel, in mesocycleId: String?, microcycleIndex: Int?) async throws -> WorkoutSessionModel {
            guard let planned else { throw TrainingTabTestError.failed }
            return planned
        }

        var gymProfiles: [GymProfileModel] = []
        private(set) var gymOfTheDay: String?
        func trainingGym(for template: WorkoutTemplateModel) -> GymProfileModel? { gymProfiles.first { $0.id == gymOfTheDay } }
        func setTodaysGym(_ gymId: String?) { gymOfTheDay = gymId }
        var standIns: [StandIn] = []
        func dropStandIns(_ ids: [String]) { standIns.removeAll { ids.contains($0.id) } }
        func standingIn(_ template: WorkoutTemplateModel, in mesocycleId: String?, microcycleIndex: Int?) -> WorkoutTemplateModel { template }

        var currentUser: UserModel?
        var activeSession: WorkoutSessionModel?
        var mesocycles: [Mesocycle] = []
        var allWorkoutTemplates: [WorkoutTemplateModel] = []
        var allExercises: [ExerciseModel] = []
        private(set) var savedTemplates: [WorkoutTemplateModel] = []

        func saveWorkoutTemplate(workoutTemplate: WorkoutTemplateModel, image: PlatformImage?) async throws {
            savedTemplates.append(workoutTemplate)
        }
        var startWorkoutError: Error?
        var deleteError: Error?
        var sessionAfterStart: WorkoutSessionModel?
        private(set) var startedIn: [String?] = []
        private(set) var startedMicrocycles: [Int?] = []
        private(set) var updatedSessions: [WorkoutSessionModel] = []
        private(set) var deletedTemplateIds: [String] = []
        private(set) var didDeleteActiveSession = false

        func startWorkout(for template: WorkoutTemplateModel, in mesocycleId: String?, microcycleIndex: Int?) async throws {
            if let startWorkoutError { throw startWorkoutError }
            startedIn.append(mesocycleId)
            startedMicrocycles.append(microcycleIndex)
            activeSession = sessionAfterStart
        }

        func updateActiveSession(_ session: WorkoutSessionModel) throws { updatedSessions.append(session) }

        func deleteActiveSession() throws {
            didDeleteActiveSession = true
            activeSession = nil
        }

        func deleteWorkoutTemplate(id: String) async throws {
            if let deleteError { throw deleteError }
            deletedTemplateIds.append(id)
        }

        func getPreference(templateId: String) -> ExerciseUnitPreference {
            ExerciseUnitPreference(exerciseModelId: templateId)
        }
    }

    final class Router: WorkoutTemplateDetailRouter {
        func showShareToFollowerView(delegate: ShareToFollowerDelegate) { }
        func showVisitGymView(delegate: VisitGymDelegate) { }
        private(set) var editedMesocycleIds: [String] = []
        func showEditMesocycleView(delegate: EditMesocycleDelegate) { editedMesocycleIds.append(delegate.mesocycle.id) }
        let router: AnyRouter = TestRouting.anyRouter
        private(set) var shown: [String] = []
        private(set) var exerciseDetailDelegates: [ExerciseModelDetailDelegate] = []
        private(set) var createWorkoutDelegates: [CreateWorkoutDelegate] = []

        func showDevSettingsView() { shown.append("devSettings") }
        func showWorkoutTrackerView() { shown.append("tracker") }

        func showCreateWorkoutView(delegate: CreateWorkoutDelegate) {
            shown.append("createWorkout")
            createWorkoutDelegates.append(delegate)
        }

        func showExerciseModelDetailView(delegate: ExerciseModelDetailDelegate) {
            shown.append("exerciseDetail")
            exerciseDetailDelegates.append(delegate)
        }
    }

    struct Screen {
        let presenter: WorkoutTemplateDetailPresenter
        let interactor: Interactor
        let router: Router
    }

    func makeScreen(active: WorkoutSessionModel? = nil) -> Screen {
        let interactor = Interactor()
        interactor.activeSession = active
        let router = Router()
        return Screen(
            presenter: WorkoutTemplateDetailPresenter(interactor: interactor, router: router),
            interactor: interactor,
            router: router
        )
    }

    // MARK: - Set targets

    /// Whole set counts read as whole numbers; a half set earned from an assisting muscle keeps
    /// its decimal rather than being rounded away.
    @Test("Test Half Sets Keep Their Decimal And Whole Sets Do Not")
    func testHalfSetsKeepTheirDecimalAndWholeSetsDoNot() {
        func sets(_ value: Double) -> String {
            Format.sets(TargetMuscleSummary(muscle: .chest, weightedTargetSets: value, exerciseCount: 1).weightedTargetSets)
        }

        #expect(sets(3.0) == "3 sets")
        #expect(sets(1.5) == "1.5 sets")
        #expect(sets(0) == "0 sets")
    }

    /// The rep target under each set in a template: a range, a ceiling from one, or a floor.
    @Test("Test A Set Target Describes Its Rep Range")
    func testASetTargetDescribesItsRepRange() {
        #expect(SetTarget(setNumber: 1, minReps: 8, maxReps: 12).repTargetDescription == "8–12 reps")
        #expect(SetTarget(setNumber: 1, maxReps: 12).repTargetDescription == "1–12 reps")
        #expect(SetTarget(setNumber: 1, minReps: 8).repTargetDescription == "8+ reps")
        #expect(SetTarget(setNumber: 1).repTargetDescription == "No target set")
    }

    // MARK: - Starting the workout

    @Test("Test Starting The Workout Runs It Against Its Program")
    func testStartingTheWorkoutRunsItAgainstItsMesocycle() async {
        let screen = makeScreen()

        screen.presenter.onStartWorkoutPressed(
            onStartWorkout: nil,
            workoutTemplate: TrainingTabFixture.template("Push"),
            mesocycleId: "program-1"
        )
        await TestManagers.eventually { !screen.interactor.startedIn.isEmpty }

        #expect(screen.interactor.startedIn == ["program-1"])
    }

    /// A deload week starts from lighter numbers, so the session is rewritten the moment it is
    /// created rather than leaving the user to drop every weight by hand.
    @Test("Test A Deload Week Rewrites The Session It Just Started")
    func testADeloadWeekRewritesTheSessionItJustStarted() async {
        let screen = makeScreen()
        screen.interactor.sessionAfterStart = TrainingTabFixture.session(
            id: "live",
            on: TrainingTabFixture.date(day: 11),
            finished: false
        )

        screen.presenter.onStartWorkoutPressed(
            onStartWorkout: nil,
            workoutTemplate: TrainingTabFixture.template("Push"),
            mesocycleId: "program-1",
            isDeloadCycle: true
        )
        await TestManagers.eventually { !screen.interactor.updatedSessions.isEmpty }

        #expect(screen.interactor.updatedSessions.count == 1)
    }

    @Test("Test An Ordinary Week Leaves The Session Alone")
    func testAnOrdinaryWeekLeavesTheSessionAlone() async {
        let screen = makeScreen()
        screen.interactor.sessionAfterStart = TrainingTabFixture.session(
            id: "live",
            on: TrainingTabFixture.date(day: 11),
            finished: false
        )

        screen.presenter.onStartWorkoutPressed(
            onStartWorkout: nil,
            workoutTemplate: TrainingTabFixture.template("Push"),
            mesocycleId: nil
        )
        await TestManagers.eventually { !screen.interactor.startedIn.isEmpty }
        try? await Task.sleep(for: .milliseconds(100))

        #expect(screen.interactor.updatedSessions.isEmpty)
    }

    /// A workout already in progress is the user's unsaved work, so starting another asks first
    /// and discards nothing until they answer.
    @Test("Test A Running Workout Is Not Discarded Without Asking")
    func testARunningWorkoutIsNotDiscardedWithoutAsking() async {
        let live = TrainingTabFixture.session(id: "live", on: TrainingTabFixture.date(day: 11), finished: false)
        let screen = makeScreen(active: live)

        screen.presenter.onStartWorkoutPressed(
            onStartWorkout: nil,
            workoutTemplate: TrainingTabFixture.template("Push"),
            mesocycleId: nil
        )
        try? await Task.sleep(for: .milliseconds(150))

        #expect(screen.interactor.startedIn.isEmpty)
        #expect(!screen.interactor.didDeleteActiveSession)
        #expect(screen.router.shown.isEmpty)
    }

    // MARK: - Deleting

    @Test("Test Deleting The Workout Removes It And Leaves The Screen")
    func testDeletingTheWorkoutRemovesItAndLeavesTheScreen() async {
        let screen = makeScreen()
        var dismissed = false

        await screen.presenter.deleteWorkout(template: TrainingTabFixture.template("Push"), onDismiss: { dismissed = true })

        #expect(screen.interactor.deletedTemplateIds == ["push"])
        #expect(dismissed)
    }

    /// A delete that fails keeps the user on the workout, with the spinner cleared so they can try
    /// again — leaving it spinning would strand them on a screen that looks busy forever.
    @Test("Test A Failed Delete Keeps The Workout And Clears The Spinner")
    func testAFailedDeleteKeepsTheWorkoutAndClearsTheSpinner() async {
        let screen = makeScreen()
        screen.interactor.deleteError = TrainingTabTestError.failed
        var dismissed = false

        await screen.presenter.deleteWorkout(template: TrainingTabFixture.template("Push"), onDismiss: { dismissed = true })

        #expect(!dismissed)
        #expect(!screen.presenter.isDeleting)
    }

    // MARK: - Rows

    @Test("Test Pressing An Exercise Opens Its Own Detail")
    func testPressingAnExerciseOpensItsOwnDetail() {
        let screen = makeScreen()

        screen.presenter.onExercisePressed(TrainingTabFixture.exercise("Bench"))

        #expect(screen.router.exerciseDetailDelegates.first?.exerciseModel.name == "Bench")
        #expect(screen.interactor.trackedEventNames == ["WorkoutTemplateDetailView_Exercise_Press"])
    }

    /// Editing opens the builder on this workout rather than a blank one.
    @Test("Test Editing Opens The Builder On This Workout")
    func testEditingOpensTheBuilderOnThisWorkout() {
        let screen = makeScreen()

        screen.presenter.onEditWorkoutPressed(template: TrainingTabFixture.template("Push"))

        #expect(screen.router.createWorkoutDelegates.first?.workoutTemplate?.name == "Push")
    }
}
