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

/// The Training tab's root: the calendar strip of what has been logged, the shortcut into an empty
/// workout, and the doors to the mesocycle, workout and history libraries.
///
/// The risk is the calendar. Markers are built in one pass keyed by day, so anything keyed on the
/// raw logged timestamp would give every session its own cell, and rest days are sessions too but
/// must never mark a day.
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
        var mesocycles: [Mesocycle] = []
        var activeSession: WorkoutSessionModel?
        var workoutSessions: [WorkoutSessionModel] = []
        var favouriteGymProfile: GymProfileModel?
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
        func showMacrocyclesView() { shown.append("macrocycles") }
        func showBlockEndView() { shown.append("blockEnd") }
        func showFinishedBlocksView() { shown.append("finishedBlocks") }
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
        func showEditMesocycleView(delegate: EditMesocycleDelegate) { shown.append("editProgram") }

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

    // MARK: - Calendar markers

    /// Two workouts on one day are one cell showing two, not two cells. A marker keyed on the
    /// logged time rather than the day would give each its own key and the strip would never
    /// badge anything.
    @Test("Test Two Workouts On One Day Are One Marker")
    func testTwoWorkoutsOnOneDayAreOneMarker() {
        let morning = TrainingTabFixture.date(day: 11, hour: 7)
        let evening = TrainingTabFixture.date(day: 11, hour: 19)
        let screen = makeScreen(sessions: [
            TrainingTabFixture.session(id: "s1", on: morning),
            TrainingTabFixture.session(id: "s2", on: evening)
        ])

        let markers = screen.presenter.loggedWorkoutMarkersByDay()

        #expect(markers.count == 1)
        #expect(markers[TrainingTabFixture.calendar.startOfDay(for: morning)] == .sessions(colours: [nil, nil]))
    }

    @Test("Test Separate Days Get Separate Markers")
    func testSeparateDaysGetSeparateMarkers() {
        let wednesday = TrainingTabFixture.date(day: 11)
        let friday = TrainingTabFixture.date(day: 13)
        let screen = makeScreen(sessions: [
            TrainingTabFixture.session(id: "s1", on: wednesday),
            TrainingTabFixture.session(id: "s2", on: friday)
        ])

        let markers = screen.presenter.loggedWorkoutMarkersByDay()

        #expect(markers[TrainingTabFixture.calendar.startOfDay(for: wednesday)] == .sessions(colours: [nil]))
        #expect(markers[TrainingTabFixture.calendar.startOfDay(for: friday)] == .sessions(colours: [nil]))
    }

    /// A workout still in progress has not been logged yet, so it must not tick its day.
    @Test("Test A Workout Still Running Is Not Marked")
    func testAWorkoutStillRunningIsNotMarked() {
        let screen = makeScreen(sessions: [
            TrainingTabFixture.session(id: "s1", on: TrainingTabFixture.date(day: 11), finished: false)
        ])

        #expect(screen.presenter.loggedWorkoutMarkersByDay().isEmpty)
    }

    /// Rest days are sessions so the mesocycle can count them, past or pre-created for days ahead.
    /// Neither kind is a workout, so neither marks its day.
    @Test("Test Rest Days Are Not Marked")
    func testRestDaysAreNotMarked() {
        let screen = makeScreen(sessions: [
            TrainingTabFixture.session(id: "past-rest", name: "Rest", on: TrainingTabFixture.date(day: 11), isRestDay: true),
            TrainingTabFixture.session(id: "future-rest", name: "Rest", on: Date().addingTimeInterval(86_400), isRestDay: true)
        ])

        #expect(screen.presenter.loggedWorkoutMarkersByDay().isEmpty)
    }

    /// Each workout is one stroke in its mesocycle's colour, in the order they were done; one
    /// outside any mesocycle, or in one since deleted, takes the accent.
    @Test("Test Each Workout Wears Its Mesocycle's Colour")
    func testEachWorkoutWearsItsMesocyclesColour() {
        let screen = makeScreen(sessions: [
            TrainingTabFixture.session(id: "evening", on: TrainingTabFixture.date(day: 11, hour: 19), mesocycleId: "strength"),
            TrainingTabFixture.session(id: "morning", on: TrainingTabFixture.date(day: 11, hour: 7), mesocycleId: "hypertrophy"),
            TrainingTabFixture.session(id: "blank", on: TrainingTabFixture.date(day: 11, hour: 12)),
            TrainingTabFixture.session(id: "gone", on: TrainingTabFixture.date(day: 11, hour: 21), mesocycleId: "deleted")
        ])
        screen.interactor.mesocycles = [
            Mesocycle(id: "hypertrophy", authorId: "author-1", name: "Hypertrophy", icon: "dumbbell", colour: "#0000FF"),
            Mesocycle(id: "strength", authorId: "author-1", name: "Strength", icon: "dumbbell", colour: "#FF9500")
        ]

        let marker = screen.presenter.loggedWorkoutMarkersByDay()[TrainingTabFixture.calendar.startOfDay(for: TrainingTabFixture.date(day: 11))]

        #expect(marker == .sessions(colours: ["#0000FF", nil, "#FF9500", nil]))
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

// MARK: - Workout template detail

/// One saved workout: the muscles it targets, starting it, editing it and deleting it.
///
/// The muscle summary is the derived state worth pinning. Set counts are weighted — a muscle the
/// exercise only assists counts half — and the same muscle is summed across exercises, so a screen
/// claiming "12 sets for chest" has to be arithmetic rather than a row count.
@MainActor
struct TrainingTemplateDetailPresenterTests {

    final class Interactor: SpyGlobalInteractor, WorkoutTemplateDetailInteractor {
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

    private func entry(_ name: String, muscles: [Muscles: MuscleTargetType], sets: Int) -> WorkoutTemplateExercise {
        WorkoutTemplateExercise(
            exercise: TrainingTabFixture.exercise(name, muscles: muscles),
            setTargets: (1...max(sets, 1)).prefix(sets).map { SetTarget(setNumber: $0) },
            setRestTimers: false
        )
    }

    // MARK: - Target muscles

    /// A muscle the exercise only assists earns half a set, because three sets of bench press is
    /// not three sets of triceps work.
    @Test("Test An Assisting Muscle Counts For Half A Set")
    func testAnAssistingMuscleCountsForHalfASet() {
        let screen = makeScreen()
        let bench = entry("Bench", muscles: [.chest: .primary, .triceps: .secondary], sets: 3)

        let summaries = screen.presenter.targetMuscleSummaries(exercises: [bench])

        #expect(summaries.map(\.muscle) == [.chest, .triceps])
        #expect(summaries.first?.weightedTargetSets == 3.0)
        #expect(summaries.last?.weightedTargetSets == 1.5)
    }

    @Test("Test One Muscle Sums Across Every Exercise That Hits It")
    func testOneMuscleSumsAcrossEveryExerciseThatHitsIt() {
        let screen = makeScreen()
        let exercises = [
            entry("Bench", muscles: [.chest: .primary], sets: 3),
            entry("Fly", muscles: [.chest: .primary], sets: 2)
        ]

        let summaries = screen.presenter.targetMuscleSummaries(exercises: exercises)

        #expect(summaries.count == 1)
        #expect(summaries.first?.weightedTargetSets == 5.0)
        #expect(summaries.first?.exerciseCount == 2)
    }

    /// Ordering is by muscle name so the same workout always reads the same way — a dictionary
    /// walked in its own order would reshuffle the list between openings.
    @Test("Test Muscles Are Listed Alphabetically")
    func testMusclesAreListedAlphabetically() {
        let screen = makeScreen()
        let exercises = [
            entry("Squat", muscles: [.quads: .primary, .glutes: .primary, .abs: .secondary], sets: 3)
        ]

        let summaries = screen.presenter.targetMuscleSummaries(exercises: exercises)

        #expect(summaries.map(\.muscle.name) == ["Abs", "Glutes", "Quads"])
    }

    /// An exercise nobody has given a set target to contributes nothing, rather than counting as a
    /// muscle worked zero times.
    @Test("Test An Exercise With No Set Targets Is Left Out")
    func testAnExerciseWithNoSetTargetsIsLeftOut() {
        let screen = makeScreen()
        let placeholder = WorkoutTemplateExercise(
            exercise: TrainingTabFixture.exercise("Curl", muscles: [.biceps: .primary]),
            setTargets: [],
            setRestTimers: false
        )

        #expect(screen.presenter.targetMuscleSummaries(exercises: [placeholder]).isEmpty)
    }

    @Test("Test An Empty Workout Targets Nothing")
    func testAnEmptyWorkoutTargetsNothing() {
        let screen = makeScreen()

        #expect(screen.presenter.targetMuscleSummaries(exercises: []).isEmpty)
    }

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
