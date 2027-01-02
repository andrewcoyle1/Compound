//
//  TodaysWorkoutCardPresenterTests.swift
//  CompoundUnitTests
//

import Testing
import Foundation
import SwiftUI
@testable import Compound

/// Today's workout card: Start goes straight into the tracker, and a deload microcycle's weight
/// cut is applied however the workout is started.
@MainActor
struct TodaysWorkoutCardPresenterTests {

    private final class Interactor: SpyGlobalInteractor, TodaysWorkoutCardInteractor {
        var agenda: TrainingHabitAgenda?
        func trainingAgenda(now: Date) -> TrainingHabitAgenda? { agenda }
        private(set) var movedToTomorrow = 0
        func moveTrainingToTomorrow() async { movedToTomorrow += 1 }
        var lighterAsk: LighterAsk?
        var planLightWorkouts: [LighterAsk] = []
        func askForLighter(_ ask: LighterAsk?) { lighterAsk = ask }
        var canReadSleep = false
        var sleepAnswer: SleepAnswer?
        func answerAboutSleep(_ answer: SleepAnswer) { sleepAnswer = answer }
        var night: ShortNightReading?
        func shortNight(now: Date) -> ShortNightReading? { night }
        var activeMesocycle: Mesocycle?
        var activeMesocycleRun: MesocycleSchedule.Run?
        var workoutSessions: [WorkoutSessionModel] = []
        var activeSession: WorkoutSessionModel?
        private(set) var startedTemplateIds: [String] = []
        private(set) var startedMicrocycles: [Int?] = []
        private(set) var plannedMicrocycles: [Int?] = []
        var startError: Error?

        func skipScheduledWorkout(_ slot: MesocycleSchedule.Slot) async throws { }

        func deleteActiveSession() throws { activeSession = nil }

        var currentUser: UserModel? = UserModel(userId: "author-1")
        var preferences: [String: ExerciseUnitPreference] = [:]
        /// What the planned session's exercises are; one 100 kg × 8 bench press by default.
        var plannedExercises: [WorkoutExerciseModel] = [WorkoutExerciseModel(
            id: "e1",
            authorId: "author-1",
            templateId: "ex",
            name: "Bench Press",
            trackingMode: .weightReps,
            index: 1,
            sets: [WorkoutSetModel(id: "s1", authorId: "author-1", index: 1, reps: 8, weightKg: 100, isWarmup: false, dateCreated: Date())]
        )]

        func getPreference(templateId: String) -> ExerciseUnitPreference {
            preferences[templateId] ?? ExerciseUnitPreference(exerciseModelId: templateId)
        }

        func plannedSession(for template: WorkoutTemplateModel, in mesocycleId: String?, microcycleIndex: Int?) async throws -> WorkoutSessionModel {
            if let startError { throw startError }
            plannedMicrocycles.append(microcycleIndex)
            return WorkoutSessionModel(
                id: "started",
                authorId: "author-1",
                name: template.name,
                workoutTemplateId: template.id,
                mesocycleId: mesocycleId,
                dateCreated: Date(),
                exercises: plannedExercises
            )
        }

        func startWorkout(for template: WorkoutTemplateModel, in mesocycleId: String?, microcycleIndex: Int?) async throws {
            activeSession = try await plannedSession(for: template, in: mesocycleId, microcycleIndex: microcycleIndex)
            startedTemplateIds.append(template.id)
            startedMicrocycles.append(microcycleIndex)
        }

        func updateActiveSession(_ session: WorkoutSessionModel) throws {
            activeSession = session
        }
    }

    private final class Router: TodaysWorkoutCardRouter {
        func showShorterView(presenter: TodaysWorkoutCardPresenter, onPutOff: @escaping () -> Void) { shown.append("shorter") }
        private(set) var stopTelling: (() -> Void)?
        func showShortNightView(night: ShortNightReading, onStop: @escaping () -> Void) {
            shown.append("shortNight")
            stopTelling = onStop
        }
        func dismissLastScreen() { shown.append("dismissLast") }
        let router: AnyRouter = TestRouting.anyRouter
        private(set) var shown: [String] = []
        private(set) var detailDelegates: [WorkoutTemplateDetailDelegate] = []
        private(set) var dialogTitles: [String] = []

        func showWorkoutTrackerView() { shown.append("tracker") }
        func showWorkoutTemplateDetailView(delegate: WorkoutTemplateDetailDelegate) {
            shown.append("templateDetail")
            detailDelegates.append(delegate)
        }
        private(set) var openedSessionIds: [String] = []
        func showWorkoutSessionDetailView(delegate: WorkoutSessionDetailDelegate) {
            shown.append("sessionDetail")
            openedSessionIds.append(delegate.initialSession.id)
        }
        func showConfirmationDialog(title: String, subtitle: String?, buttons: (@Sendable () -> AnyView)?) {
            dialogTitles.append(title)
        }
        func showSimpleAlert(title: String, subtitle: String?) { shown.append("alert") }
    }

    private let day = WorkoutTemplateModel(
        id: "push",
        authorId: "author-1",
        name: "Push",
        exercises: [WorkoutTemplateExercise(exercise: .mock, setRestTimers: false)]
    )

    private struct Screen {
        let presenter: TodaysWorkoutCardPresenter
        let interactor: Interactor
        let router: Router
    }

    private func makeScreen(deload: DeloadType = .none, cycles: Int = 4, active: WorkoutSessionModel? = nil) -> Screen {
        let mesocycle = Mesocycle(
            id: "meso-1",
            authorId: "author-1",
            name: "Block",
            icon: "dumbbell",
            colour: "#FF0000",
            numMicrocycles: cycles,
            deload: deload,
            periodisation: false,
            workoutTemplates: [day],
            dateCreated: Date(timeIntervalSince1970: 0)
        )
        let interactor = Interactor()
        interactor.activeMesocycle = mesocycle
        interactor.activeMesocycleRun = MesocycleSchedule.Run(mesocycle: mesocycle, startedAt: Date(timeIntervalSince1970: 0))
        interactor.activeSession = active
        let router = Router()
        return Screen(presenter: TodaysWorkoutCardPresenter(interactor: interactor, router: router), interactor: interactor, router: router)
    }

    /// After a long gap: the first set of each exercise, with its warm-ups, or the whole workout.
    @Test("Test A Small Start Keeps Each Exercise's First Set")
    func testASmallStart() async throws {
        let screen = makeScreen()
        let sets = (1...4).map { index in
            WorkoutSetModel(id: "s\(index)", authorId: "author-1", index: index, reps: 8, weightKg: 100, isWarmup: index == 1, dateCreated: Date())
        }
        screen.interactor.plannedExercises = ["Bench Press", "Row"].enumerated().map { index, name in
            WorkoutExerciseModel(
                id: name, authorId: "author-1", templateId: name, name: name, trackingMode: .weightReps, index: index + 1, sets: sets
            )
        }
        #expect(!screen.presenter.offersSmallStart)
        await screen.presenter.loadTargets()
        #expect(screen.presenter.setCounts == TodaysWorkoutCardPresenter.SetCounts(all: 6, small: 2, light: 4))
        #expect(screen.presenter.offersSmallStart)
        #expect(screen.presenter.smallStartText == "2 sets, ~5 min")

        screen.presenter.onComebackStartPressed()

        #expect(await TestManagers.eventually { screen.router.shown == ["tracker"] })
        let session = try #require(screen.interactor.activeSession)
        #expect(session.exercises.map { $0.sets.map(\.id) } == [["s1", "s2"], ["s1", "s2"]])
        #expect(session.exercises.first?.sets.last?.weightKg == 100)
        #expect(session.isShort == true)
    }

    @Test("Test The Whole Workout Keeps Its Sets")
    func testTheWholeWorkoutAfterAGap() async {
        let screen = makeScreen()
        await screen.presenter.loadTargets()
        // One set is already as small as it gets.
        #expect(!screen.presenter.offersSmallStart)
        screen.presenter.onComebackStartPressed()
        #expect(await TestManagers.eventually { screen.router.shown == ["tracker"] })
        #expect(screen.interactor.activeSession?.exercises.first?.sets.count == 1)
    }

    /// On a rest day the card offers the workout after it, for a user who would rather train.
    @Test("Test A Rest Day Offers The Next Workout")
    func testARestDayOffersTheNextWorkout() async {
        let rest = WorkoutTemplateModel(id: "rest", authorId: "author-1", name: "Rest", exercises: [])
        let pull = WorkoutTemplateModel(id: "pull", authorId: "author-1", name: "Pull", exercises: day.exercises)
        let screen = makeScreen()
        let mesocycle = Mesocycle(
            id: "meso-1", authorId: "author-1", name: "Block", icon: "dumbbell", colour: "#FF0000",
            numMicrocycles: 4, workoutTemplates: [day, rest, pull], dateCreated: Date(timeIntervalSince1970: 0)
        )
        screen.interactor.activeMesocycle = mesocycle
        screen.interactor.activeMesocycleRun = MesocycleSchedule.Run(mesocycle: mesocycle, startedAt: Date(timeIntervalSince1970: 0))
        let yesterday = Date().addingTimeInterval(-86_400)
        let today = Calendar.current.startOfDay(for: Date())
        screen.interactor.workoutSessions = [
            WorkoutSessionModel(authorId: "author-1", name: "Push", workoutTemplateId: "push", mesocycleId: "meso-1",
                                dateCreated: yesterday, endedAt: yesterday, exercises: []),
            WorkoutSessionModel(authorId: "author-1", name: "Rest", workoutTemplateId: "rest", mesocycleId: "meso-1",
                                dateCreated: today, endedAt: today, exercises: [], isRestDay: true)
        ]

        #expect(screen.presenter.isTodayRestDay)
        #expect(screen.presenter.nextWorkoutName == "Pull")
        screen.presenter.onStartPressed()

        #expect(await TestManagers.eventually { screen.interactor.startedTemplateIds == ["pull"] })
    }

    /// The day says when, the plan only what: a picked day waits for the next workout, rest or not.
    @Test("Test A Picked Day Outranks The Plan's Rest")
    func testAPickedDayOutranksTheRest() async {
        let rest = WorkoutTemplateModel(id: "rest", authorId: "author-1", name: "Rest", exercises: [])
        let pull = WorkoutTemplateModel(id: "pull", authorId: "author-1", name: "Pull", exercises: day.exercises)
        let screen = makeScreen()
        let mesocycle = Mesocycle(
            id: "meso-1", authorId: "author-1", name: "Block", icon: "dumbbell", colour: "#FF0000",
            numMicrocycles: 4, workoutTemplates: [day, rest, pull], dateCreated: Date(timeIntervalSince1970: 0)
        )
        screen.interactor.activeMesocycle = mesocycle
        screen.interactor.activeMesocycleRun = MesocycleSchedule.Run(mesocycle: mesocycle, startedAt: Date(timeIntervalSince1970: 0))
        let now = Date()
        let yesterday = now.addingTimeInterval(-86_400)
        let today = Calendar.current.startOfDay(for: now)
        screen.interactor.workoutSessions = [
            WorkoutSessionModel(authorId: "author-1", name: "Push", workoutTemplateId: "push", mesocycleId: "meso-1",
                                dateCreated: yesterday, endedAt: yesterday, exercises: []),
            // The plan logs its rest day itself.
            WorkoutSessionModel(authorId: "author-1", name: "Rest", workoutTemplateId: "rest", mesocycleId: "meso-1",
                                dateCreated: today, endedAt: today, exercises: [], isRestDay: true)
        ]
        #expect(screen.presenter.isTodayRestDay)

        screen.interactor.agenda = TrainingHabitAgenda(
            habit: TrainingHabit(days: Array(1...7), cue: "After work", minutes: 1_050), goal: 7, workouts: [yesterday], now: now
        )

        #expect(!screen.presenter.isTodayRestDay)
        #expect(screen.presenter.todaysWorkoutTemplate?.name == "Pull")
        #expect(screen.presenter.completedSession == nil)
        #expect(screen.presenter.stageLines.first == "After work")
        screen.presenter.onStartPressed()
        #expect(await TestManagers.eventually { screen.interactor.startedTemplateIds == ["pull"] })
        #expect(screen.interactor.startedMicrocycles == [1])
    }

    @Test("Test Shorter Offers Another Day, And Ten Minutes Where That Is Shorter")
    func testShorter() async {
        let screen = makeScreen()
        await screen.presenter.loadTargets()
        // One set is as short as it gets.
        #expect(screen.presenter.shorterChoices.contains(.tomorrow))
        #expect(!screen.presenter.shorterChoices.contains(.tenMinutes))
        var putOff = 0
        screen.presenter.onShorterPressed { putOff += 1 }
        #expect(screen.router.shown == ["shorter"])
        // Its weight can still come down.
        #expect(screen.presenter.shorterChoice == .lighter)
        screen.presenter.shorterChoice = .tomorrow

        screen.presenter.onShorterConfirmed { putOff += 1 }

        #expect(await TestManagers.eventually { putOff == 1 })
        #expect(screen.interactor.movedToTomorrow == 1)
        #expect(screen.interactor.startedTemplateIds.isEmpty)
    }

    @Test("Make it lighter cuts today's workout once, and can be undone")
    func lighter() async throws {
        let screen = makeScreen()
        let (presenter, interactor) = (screen.presenter, screen.interactor)
        interactor.plannedExercises = [WorkoutExerciseModel(
            id: "e1", authorId: "author-1", templateId: "ex", name: "Squat", trackingMode: .weightReps, index: 1,
            sets: (1...5).map {
                WorkoutSetModel(id: "s\($0)", authorId: "author-1", index: $0, reps: 6, weightKg: 100, isWarmup: $0 == 1, dateCreated: Date())
            }
        )]
        await presenter.loadTargets()
        #expect(presenter.shorterChoices == [.lighter, .tenMinutes, .tomorrow, .skip])

        presenter.onShorterPressed { }
        presenter.onShorterConfirmed { }

        // It waits to be started.
        #expect(interactor.startedTemplateIds.isEmpty)
        #expect(presenter.lightDay == .asked)
        await presenter.loadTargets()
        #expect(presenter.targets == ["Squat · 90 kg × 6"])
        #expect(presenter.setCounts?.light == 2)
        #expect(presenter.stageLines.contains("2 sets") && presenter.stageLines.contains("10% less weight"))
        #expect(!presenter.shorterChoices.contains(.lighter))

        presenter.onStartPressed()
        #expect(await TestManagers.eventually { screen.router.shown.last == "tracker" })
        let session = try #require(interactor.activeSession)
        #expect(session.isDeload == true)
        #expect(session.exercises[0].workingSets.map(\.weightKg) == [90, 90])
        #expect(session.exercises[0].sets.count == 3)

        presenter.onDoAllOfItPressed()
        #expect(presenter.lightDay == nil)
        await presenter.loadTargets()
        #expect(presenter.targets == ["Squat · 100 kg × 6"])
    }

    @Test("The plan's light lift is cut once without asking, and can be put off, shortened or done whole")
    func planLight() async throws {
        let screen = makeScreen()
        let (presenter, interactor) = (screen.presenter, screen.interactor)
        interactor.plannedExercises = [WorkoutExerciseModel(
            id: "e1", authorId: "author-1", templateId: "ex", name: "Squat", trackingMode: .weightReps, index: 1,
            sets: (1...4).map {
                WorkoutSetModel(id: "s\($0)", authorId: "author-1", index: $0, reps: 6, weightKg: 100, isWarmup: false, dateCreated: Date())
            }
        )]
        interactor.planLightWorkouts = [LighterAsk(day: Date(), mesocycleId: "meso-1", round: 1, templateId: "push")]

        #expect(presenter.lightDay == .plan)
        await presenter.loadTargets()
        #expect(presenter.targets == ["Squat · 90 kg × 6"])
        #expect(presenter.stageTitle.hasSuffix(", lighter"))
        #expect(presenter.stageLines.contains("2 sets") && presenter.stageLines.contains("10% less weight"))
        #expect(presenter.shorterChoices == [.tenMinutes, .tomorrow, .skip])
        #expect(interactor.sleepAnswer == nil)

        presenter.onStartPressed()
        #expect(await TestManagers.eventually { screen.router.shown.last == "tracker" })
        #expect(interactor.activeSession?.exercises[0].sets.map(\.weightKg) == [90, 90])

        presenter.onDoAllOfItPressed()
        #expect(presenter.lightDay == nil)
        await presenter.loadTargets()
        #expect(presenter.targets == ["Squat · 100 kg × 6"])
    }

    @Test("The first lighter day asks about sleep, and only that one")
    func sleepIsAskedOnce() {
        let screen = makeScreen()
        let presenter = screen.presenter
        presenter.shorterChoice = .lighter

        presenter.onShorterConfirmed { }
        #expect(screen.interactor.sleepAnswer == nil, "There is no Apple Health to read")

        screen.interactor.canReadSleep = true
        presenter.onShorterConfirmed { }
        guard case .asked = screen.interactor.sleepAnswer else {
            Issue.record("It wasn't asked")
            return
        }

        screen.interactor.sleepAnswer = .declined
        presenter.onShorterConfirmed { }
        #expect(screen.interactor.sleepAnswer == .declined)
    }

    @Test("A short night is said over a workout that waits, and changes nothing in it")
    func shortNight() async {
        let screen = makeScreen()
        let presenter = screen.presenter
        #expect(presenter.shortNight == nil)

        screen.interactor.night = .mock
        #expect(presenter.shortNight == .mock)
        #expect(presenter.lightDay == nil)

        presenter.shorterChoice = .lighter
        presenter.onShorterConfirmed { }
        #expect(presenter.shortNight == nil, "A workout made lighter is settled")

        presenter.onDoAllOfItPressed()
        presenter.onShortNightPressed(.mock)
        screen.router.stopTelling?()
        #expect(screen.router.shown.last == "shortNight")
        #expect(screen.interactor.sleepAnswer == .declined)
    }

    @Test("A lighter day takes its share of the usual time, and isn't part of it")
    func lighterTime() {
        var template = day
        template.exercises[0].setTargets = (1...4).map { SetTarget(setNumber: $0, setType: .standard) }
        var light = finished("push", minutes: 20, daysAgo: 1)
        light.isDeload = true
        let history = [light, finished("push", minutes: 60, daysAgo: 2)]
        #expect(TodaysWorkoutCardPresenter.estimatedDuration(of: template, round: 1, isLight: false, history: history) == 3_600)
        #expect(TodaysWorkoutCardPresenter.estimatedDuration(of: template, round: 1, isLight: true, history: history) == 1_800)
        #expect(TodaysWorkoutCardPresenter.estimatedDuration(of: template, round: 1, isLight: true, history: []) == 2 * 2.5 * 60)
    }

    @Test("Test Start Opens The Tracker Without The Preview")
    func testStartOpensTheTrackerWithoutThePreview() async {
        let screen = makeScreen()
        #expect(screen.presenter.canStart)

        screen.presenter.onStartPressed()

        #expect(await TestManagers.eventually { screen.router.shown == ["tracker"] })
        #expect(screen.interactor.startedTemplateIds == ["push"])
        #expect(screen.interactor.activeSession?.exercises[0].sets[0].weightKg == 100)
    }

    /// The first microcycle of a block that deloads at the start is lighter, from Start as from
    /// the Active Mesocycle screen: 90 % of the weight (`MesocycleDeload`).
    @Test("Test Start In A Deload Microcycle Cuts The Weights")
    func testStartInADeloadMicrocycleCutsTheWeights() async {
        let screen = makeScreen(deload: .start)
        #expect(screen.presenter.lightDay == .easyRound)
        // It is light already.
        await screen.presenter.loadTargets()
        #expect(!screen.presenter.shorterChoices.contains(.lighter))

        screen.presenter.onStartPressed()

        #expect(await TestManagers.eventually { screen.router.shown == ["tracker"] })
        #expect(screen.interactor.activeSession?.exercises[0].sets[0].weightKg == 90)
    }

    /// Push done yesterday filled the first microcycle, so today's Push is week 2: Start, the
    /// preview and the card's targets all run week 2's targets.
    @Test("Test Today's Workout Runs Its Own Microcycle")
    func testTodaysWorkoutRunsItsOwnMicrocycle() async {
        let screen = makeScreen()
        let yesterday = Date().addingTimeInterval(-86_400)
        screen.interactor.workoutSessions = [
            WorkoutSessionModel(authorId: "author-1", name: "Push", workoutTemplateId: "push", mesocycleId: "meso-1",
                                dateCreated: yesterday, endedAt: yesterday, exercises: [])
        ]

        screen.presenter.onTodaysWorkoutPressed()
        await screen.presenter.loadTargets()
        screen.presenter.onStartPressed()

        #expect(await TestManagers.eventually { screen.interactor.startedMicrocycles == [2] })
        #expect(screen.router.detailDelegates.first?.microcycleIndex == 2)
        #expect(screen.interactor.plannedMicrocycles.first == 2)
    }

    @Test("Test Tapping The Card Passes The Deload To The Preview")
    func testTappingTheCardPassesTheDeloadToThePreview() {
        let screen = makeScreen(deload: .start)

        screen.presenter.onTodaysWorkoutPressed()

        #expect(screen.router.detailDelegates.first?.isDeloadCycle == true)
    }

    @Test("Test Start With A Workout Running Asks First")
    func testStartWithAWorkoutRunningAsksFirst() async throws {
        let running = WorkoutSessionModel(id: "running", authorId: "author-1", name: "Legs", dateCreated: Date(), exercises: [])
        let screen = makeScreen(active: running)

        screen.presenter.onStartPressed()

        #expect(screen.router.dialogTitles == [String(localized: "Active Workout")])
        #expect(screen.interactor.startedTemplateIds.isEmpty)
        #expect(screen.router.shown.isEmpty)
    }

    @Test("Test A Failed Start Says So")
    func testAFailedStartSaysSo() async {
        let screen = makeScreen()
        screen.interactor.startError = URLError(.notConnectedToInternet)

        screen.presenter.onStartPressed()

        #expect(await TestManagers.eventually { screen.router.shown == ["alert"] })
    }

    // MARK: - Before the workout

    private func set(reps: Int? = nil, weightKg: Double? = nil, seconds: Int? = nil, meters: Double? = nil) -> WorkoutSetModel {
        WorkoutSetModel(
            id: UUID().uuidString, authorId: "author-1", index: 1, reps: reps, weightKg: weightKg,
            durationSec: seconds, distanceMeters: meters, isWarmup: false, completedAt: Date(), dateCreated: Date()
        )
    }

    /// Each target reads in the exercise's own units, whatever it tracks.
    @Test("Test A Target Reads In The Exercises Units")
    func testATargetReadsInTheExercisesUnits() {
        let kilograms = ExerciseUnitPreference(exerciseModelId: "x")
        let imperial = ExerciseUnitPreference(exerciseModelId: "x", weightUnit: .pounds, distanceUnit: .miles)
        let detail = TodaysWorkoutCardPresenter.targetDetail

        #expect(detail(set(reps: 8, weightKg: 102.5), .weightReps, kilograms) == "102.5 kg × 8")
        #expect(detail(set(reps: 8, weightKg: 100), .weightReps, imperial) == "220.5 lb × 8")
        #expect(detail(set(reps: 12, weightKg: 0), .weightReps, kilograms) == "12 reps")
        #expect(detail(set(reps: 15), .repsOnly, kilograms) == "15 reps")
        #expect(detail(set(seconds: 90), .timeOnly, kilograms) == "1:30")
        #expect(detail(set(meters: 1_609.34), .distanceTime, imperial) == "1 mi")
        #expect(detail(set(), .weightReps, kilograms) == nil)
        #expect(detail(nil, .weightReps, kilograms) == nil)
    }

    /// The targets are what Start would prefill, cut in a deload week as Start cuts them, and an
    /// exercise with nothing prefilled shows its name alone.
    @Test("Test Targets Are The Trackers Prefill")
    func testTargetsAreTheTrackersPrefill() async {
        let screen = makeScreen(deload: .start)
        screen.interactor.plannedExercises.append(WorkoutExerciseModel(
            id: "e2", authorId: "author-1", templateId: "fly", name: "Dumbbell Fly", trackingMode: .weightReps, index: 2,
            sets: [WorkoutSetModel(id: "s2", authorId: "author-1", index: 1, isWarmup: false, dateCreated: Date())]
        ))

        await screen.presenter.loadTargets()

        #expect(screen.presenter.targets == ["Bench Press · 90 kg × 8", "Dumbbell Fly"])
    }

    @Test("Test A Failed Prefill Leaves No Targets")
    func testAFailedPrefillLeavesNoTargets() async {
        let screen = makeScreen()
        screen.interactor.startError = URLError(.notConnectedToInternet)

        await screen.presenter.loadTargets()

        #expect(screen.presenter.targets.isEmpty)
        #expect(screen.interactor.trackedEventNames.contains("TodaysWorkoutCard_LoadTargets_Fail"))
    }

    @Test("Test The Block Position Reads Week And Day")
    func testTheBlockPositionReadsWeekAndDay() {
        let screen = makeScreen(cycles: 5)

        #expect(screen.presenter.mesocyclePositionText == "Week 1 of 5 · Day 1")
    }

    private func finished(_ templateId: String, minutes: Double, daysAgo: Double) -> WorkoutSessionModel {
        let start = Date().addingTimeInterval(-daysAgo * 86_400)
        return WorkoutSessionModel(
            authorId: "author-1", name: "Push", workoutTemplateId: templateId,
            dateCreated: start, endedAt: start.addingTimeInterval(minutes * 60), exercises: []
        )
    }

    /// The median of the last five times, so one long session does not set the estimate.
    @Test("Test The Duration Is The Median Of Recent Sessions")
    func testTheDurationIsTheMedianOfRecentSessions() {
        let history = [
            finished("push", minutes: 50, daysAgo: 1),
            finished("push", minutes: 120, daysAgo: 2),
            finished("push", minutes: 55, daysAgo: 3),
            finished("push", minutes: 10, daysAgo: 40),
            finished("pull", minutes: 90, daysAgo: 1)
        ]

        let seconds = TodaysWorkoutCardPresenter.estimatedDuration(of: day, history: history)

        #expect(seconds == 55 * 60)
    }

    /// Never done before: each working set at 2.5 minutes, rest included.
    @Test("Test A New Workout Is Estimated From Its Sets")
    func testANewWorkoutIsEstimatedFromItsSets() {
        var template = day
        template.exercises[0].setTargets = (1...4).map { SetTarget(setNumber: $0, setType: .standard) }

        #expect(TodaysWorkoutCardPresenter.estimatedDuration(of: template, history: []) == 4 * 2.5 * 60)
        let screen = makeScreen()
        #expect(screen.presenter.estimatedDurationText == "~5 min")
        #expect(screen.presenter.startSubtitle == "Week 1 of 4 · Day 1 · ~5 min")
    }

    // MARK: - After the workout

    /// Today's session, its duration, sets (a left/right pair once), volume and records.
    @Test("Test The Finished Workout Shows What It Came To")
    func testTheFinishedWorkoutShowsWhatItCameTo() {
        let screen = makeScreen()
        // Early today, so the session is today's whenever the test runs.
        let start = Calendar.current.startOfDay(for: Date()).addingTimeInterval(60)
        let earlier = Date().addingTimeInterval(-7 * 86_400)
        let bench = { (id: String, kilograms: Double, done: Date) in
            WorkoutExerciseModel(
                id: id, authorId: "author-1", templateId: "bench", name: "Bench Press", trackingMode: .weightReps, index: 1,
                sets: [WorkoutSetModel(id: "\(id)-1", authorId: "author-1", index: 1, reps: 5, weightKg: kilograms, isWarmup: false, completedAt: done, dateCreated: done)]
            )
        }
        let row = WorkoutExerciseModel(
            id: "row", authorId: "author-1", templateId: "row", name: "Row", trackingMode: .weightReps, index: 2,
            sets: [
                WorkoutSetModel(id: "l", authorId: "author-1", index: 1, reps: 10, weightKg: 20, side: .left, isWarmup: false, completedAt: start, dateCreated: start),
                WorkoutSetModel(id: "r", authorId: "author-1", index: 2, reps: 10, weightKg: 20, side: .right, isWarmup: false, completedAt: start, dateCreated: start)
            ]
        )
        let today = WorkoutSessionModel(
            id: "today", authorId: "author-1", name: "Push", workoutTemplateId: "push", mesocycleId: "meso-1",
            dateCreated: start, endedAt: start.addingTimeInterval(52 * 60), exercises: [bench("b2", 100, start), row]
        )
        let lastWeek = WorkoutSessionModel(
            id: "before", authorId: "author-1", name: "Other", dateCreated: earlier,
            endedAt: earlier.addingTimeInterval(3_600), exercises: [bench("b1", 90, earlier)]
        )
        screen.interactor.workoutSessions = [lastWeek, today]

        #expect(screen.presenter.isTodayCompleted)
        let summary = screen.presenter.completedSummary
        #expect(summary?.figures == "52:00 · 2 sets · 900 kg")
        // The count's own wording comes from the catalog's plural rules.
        #expect(summary?.records?.hasSuffix(" · Bench Press 100 kg × 5") == true)

        screen.presenter.onCompletedSessionPressed()

        #expect(screen.router.openedSessionIds == ["today"])
    }

    @Test("Test A Session Not Synced Yet Has No Summary")
    func testASessionNotSyncedYetHasNoSummary() {
        let screen = makeScreen()

        #expect(screen.presenter.completedSummary == nil)
        screen.presenter.onCompletedSessionPressed()
        #expect(screen.router.openedSessionIds.isEmpty)
    }
}
