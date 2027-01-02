//
//  ExerciseModelDetailPresenterTests.swift
//  CompoundUnitTests
//
//  Created by Andrew Coyle on 21/09/2026.
//

import Testing
import Foundation
import SwiftUI
@testable import Compound

/// One exercise from the library, opened to read its history.
///
/// Everything on the screen — the last times, the chart and the records — is derived from
/// the finished sessions that happened to include this exercise, walked once when the screen
/// appears. Warm-up sets and sets never marked done are left out, as they are everywhere else:
/// counting a ramp-up as training would inflate every figure on the screen.
///
/// Sessions are stored in kilograms whatever the user logs in, so the other half of this screen is
/// converting them back into the unit that exercise is logged in before anything is shown.
@MainActor
struct ExerciseModelDetailPresenterTests {

    private final class Interactor: SpyGlobalInteractor, ExerciseModelDetailInteractor {
        var currentUser: UserModel? = UserModel(userId: "user-1")
        var workoutSessions: [WorkoutSessionModel] = []
        var allEquipmentTypes: [AnyEquipment] = GymProfileModel.allEquipmentCatalog
        var allWorkoutTemplates: [WorkoutTemplateModel] = []
        var activeMesocycleRun: MesocycleSchedule.Run?
        var planned: WorkoutSessionModel?

        func plannedSession(for template: WorkoutTemplateModel, in mesocycleId: String?, microcycleIndex: Int?) async throws -> WorkoutSessionModel {
            guard let planned else { throw TrainingTabTestError.failed }
            return planned
        }

        func deloadRounding(for exercise: WorkoutExerciseModel) -> (Double) -> Double { { $0 } }

        var preferences: [String: ExerciseUnitPreference] = [:]
        private(set) var preferenceReads: [String] = []

        func getPreference(templateId: String) -> ExerciseUnitPreference {
            preferenceReads.append(templateId)
            return preferences[templateId] ?? ExerciseUnitPreference(exerciseModelId: templateId)
        }

        func deleteExerciseModel(exerciseId: String) async throws { }

        var userExercises: [ExerciseModel] = []
        var systemExercises: [ExerciseModel] = []
        var updateError: Error?

        func updateOwnExercises(_ exercises: [ExerciseModel]) async throws {
            if let updateError { throw updateError }
            userExercises = userExercises.map { old in exercises.first { $0.id == old.id } ?? old }
        }
    }

    /// Declared unguarded: the test target builds without `-DDEV`, so guarding it the way the
    /// router does would leave nothing here in some configurations and a missing requirement in
    /// others.
    private final class Router: ExerciseModelDetailRouter {
        private(set) var coachContexts: [CoachContext] = []
        func showCoach(context: CoachContext) { coachContexts.append(context) }
        let router: AnyRouter = TestRouting.anyRouter

        private(set) var workouts: [WorkoutTemplateDetailDelegate] = []

        func showWorkoutTemplateDetailView(delegate: WorkoutTemplateDetailDelegate) { workouts.append(delegate) }
        func showDevSettingsView() { }

        private(set) var musclePicks: [PickMusclesDelegate] = []
        private(set) var edits: [EditExerciseDelegate] = []
        func showEditExerciseView(delegate: EditExerciseDelegate) { edits.append(delegate) }
        private(set) var alertTitles: [String] = []
        func showPickMusclesView(delegate: PickMusclesDelegate) { musclePicks.append(delegate) }
        func showSimpleAlert(title: String, subtitle: String?) { alertTitles.append(title) }
    }

    @Test("Test Only Their Own Exercise Can Change What It Trains, And The Page Follows")
    func testSetMuscles() async {
        let interactor = Interactor()
        let router = Router()
        let presenter = ExerciseModelDetailPresenter(interactor: interactor, router: router)
        let exercise = exerciseModel()
        #expect(!presenter.canEdit(exercise))

        interactor.userExercises = [exercise]
        #expect(presenter.canEdit(exercise))
        presenter.onMusclesPressed(exercise: exercise)
        #expect(router.musclePicks.map(\.name) == ["Bench Press"])

        await presenter.setMuscles([.chest: .primary], of: exercise)
        #expect(presenter.current(exercise).muscleGroups == [.chest: .primary])

        interactor.updateError = TrainingTabTestError.failed
        await presenter.setMuscles([:], of: exercise)
        #expect(presenter.current(exercise).muscleGroups == [.chest: .primary])
        #expect(router.alertTitles == [String(localized: "Unable to Save")])
    }

    @Test("Test A Blank Exercise Of Theirs Is Filled In From The Library, And Only Theirs")
    func testFill() async throws {
        let interactor = Interactor()
        interactor.systemExercises = PrebuiltSeedData.exercises
        let presenter = ExerciseModelDetailPresenter(interactor: interactor, router: Router())
        let blank = try #require(ExerciseModel.userMocks.first { $0.name == "Cable Crossover Ladder" })
        presenter.findFillSource(for: blank)
        #expect(presenter.gaps(of: blank).isEmpty)
        #expect(presenter.fillSource == nil)

        interactor.userExercises = [blank]
        presenter.findFillSource(for: blank)
        let source = try #require(presenter.fillSource)
        #expect(source.id == "system-cable-fly")

        await presenter.fill(blank, from: source)
        let filled = presenter.current(blank)
        #expect(filled.name == blank.name)
        #expect(presenter.equipment(of: filled) != nil)
        presenter.findFillSource(for: filled)
        #expect(presenter.fillSource == nil)
    }

    private struct Screen {
        let presenter: ExerciseModelDetailPresenter
        let interactor: Interactor
        let router: Router
    }

    private let start = Date(timeIntervalSince1970: 1_000_000)

    private func day(_ offset: Int) -> Date {
        start.addingTimeInterval(TimeInterval(offset) * 86_400)
    }

    private func exerciseModel(id: String = "bench") -> ExerciseModel {
        ExerciseModel(
            id: id,
            authorId: "user-1",
            name: "Bench Press",
            trackableMetrics: [.weight, .reps],
            type: .compoundUpper,
            laterality: .bilateral,
            muscleGroups: [:],
            isBodyweight: false,
            rangeOfMotion: 1,
            stability: 1,
            bodyWeightContribution: 0,
            alternateNames: []
        )
    }

    private func set(
        _ index: Int,
        reps: Int? = 5,
        weightKg: Double? = 100,
        isWarmup: Bool = false,
        completed: Bool = true
    ) -> WorkoutSetModel {
        WorkoutSetModel(
            id: "set-\(index)-\(UUID().uuidString)",
            authorId: "user-1",
            index: index,
            reps: reps,
            weightKg: weightKg,
            isWarmup: isWarmup,
            completedAt: completed ? start : nil,
            dateCreated: start
        )
    }

    private func session(
        id: String,
        on date: Date,
        templateId: String = "bench",
        sets: [WorkoutSetModel],
        finished: Bool = true
    ) -> WorkoutSessionModel {
        WorkoutSessionModel(
            id: id,
            authorId: "user-1",
            name: "Push Day",
            dateCreated: date,
            endedAt: finished ? date : nil,
            exercises: [
                WorkoutExerciseModel(
                    id: "exercise-\(id)",
                    authorId: "user-1",
                    templateId: templateId,
                    name: "Bench Press",
                    trackingMode: .weightReps,
                    index: 1,
                    sets: sets
                )
            ]
        )
    }

    private func makeScreen(
        sessions: [WorkoutSessionModel] = [],
        weightUnit: ExerciseWeightUnit = .kilograms
    ) -> Screen {
        let interactor = Interactor()
        interactor.workoutSessions = sessions
        interactor.preferences["bench"] = ExerciseUnitPreference(exerciseModelId: "bench", weightUnit: weightUnit)
        let router = Router()
        return Screen(
            presenter: ExerciseModelDetailPresenter(interactor: interactor, router: router),
            interactor: interactor,
            router: router
        )
    }

    // MARK: - What counts as history

    /// Nothing is read until the screen appears, so an unopened screen shows no history rather than
    /// somebody else's.
    @Test("Test There Is No History Before The Screen Appears")
    func testThereIsNoHistoryBeforeTheScreenAppears() {
        let screen = makeScreen(sessions: [session(id: "s1", on: day(0), sets: [set(1)])])

        #expect(screen.presenter.stats.isEmpty)
        #expect(screen.presenter.times.isEmpty)
        #expect(screen.presenter.trend == nil)
    }

    @Test("Test Sessions With This Exercise Become Its History")
    func testSessionsWithThisExerciseBecomeItsHistory() {
        let screen = makeScreen(sessions: [
            session(id: "s1", on: day(0), sets: [set(1), set(2)]),
            session(id: "s2", on: day(7), sets: [set(1)])
        ])

        screen.presenter.onViewAppear(delegate: ExerciseModelDetailDelegate(exerciseModel: exerciseModel()))

        #expect(screen.presenter.stats.performances.count == 2)
        #expect(screen.presenter.stats.totalSets == 3)
    }

    /// Another exercise's sets belong to that exercise, however many of them share the session.
    @Test("Test Another Exercises Sets Are Not Counted")
    func testAnotherExercisesSetsAreNotCounted() {
        let screen = makeScreen(sessions: [
            session(id: "s1", on: day(0), templateId: "squat", sets: [set(1), set(2)])
        ])

        screen.presenter.onViewAppear(delegate: ExerciseModelDetailDelegate(exerciseModel: exerciseModel()))

        #expect(screen.presenter.stats.isEmpty)
    }

    /// A workout still in progress is not history yet — its figures would change under the screen.
    @Test("Test An Unfinished Workout Is Not History Yet")
    func testAnUnfinishedWorkoutIsNotHistoryYet() {
        let screen = makeScreen(sessions: [
            session(id: "s1", on: day(0), sets: [set(1)], finished: false)
        ])

        screen.presenter.onViewAppear(delegate: ExerciseModelDetailDelegate(exerciseModel: exerciseModel()))

        #expect(screen.presenter.stats.isEmpty)
    }

    /// Warm-ups and sets never marked done are excluded, as they are on the workouts screen —
    /// counting a ramp-up would make a longer warm-up look like more training.
    @Test("Test Warm Ups And Unfinished Sets Are Left Out")
    func testWarmUpsAndUnfinishedSetsAreLeftOut() {
        let screen = makeScreen(sessions: [
            session(id: "s1", on: day(0), sets: [
                set(1, reps: 10, weightKg: 40, isWarmup: true),
                set(2, reps: 5, weightKg: 100),
                set(3, reps: 5, weightKg: 100, completed: false)
            ])
        ])

        screen.presenter.onViewAppear(delegate: ExerciseModelDetailDelegate(exerciseModel: exerciseModel()))

        #expect(screen.presenter.stats.totalSets == 1)
        #expect(screen.presenter.stats.totalReps == 5)
        #expect(screen.presenter.stats.totalVolumeKg == 500)
    }

    /// A session made entirely of warm-ups is not a performance of the exercise at all, rather than
    /// one with nothing in it.
    @Test("Test A Session Of Only Warm Ups Is Not A Performance")
    func testASessionOfOnlyWarmUpsIsNotAPerformance() {
        let screen = makeScreen(sessions: [
            session(id: "s1", on: day(0), sets: [set(1, isWarmup: true), set(2, isWarmup: true)])
        ])

        screen.presenter.onViewAppear(delegate: ExerciseModelDetailDelegate(exerciseModel: exerciseModel()))

        #expect(screen.presenter.stats.isEmpty)
    }

    /// The heaviest set ever done is what the screen leads with, taken across every session rather
    /// than from the most recent one.
    @Test("Test The Heaviest Set Is The Heaviest Ever Done")
    func testTheHeaviestSetIsTheHeaviestEverDone() {
        let screen = makeScreen(sessions: [
            session(id: "s1", on: day(0), sets: [set(1, reps: 3, weightKg: 120)]),
            session(id: "s2", on: day(7), sets: [set(1, reps: 8, weightKg: 90)])
        ])

        screen.presenter.onViewAppear(delegate: ExerciseModelDetailDelegate(exerciseModel: exerciseModel()))

        #expect(screen.presenter.stats.heaviestSetKg == 120)
        #expect(screen.presenter.stats.repsAtHeaviestSet == 3)
        #expect(screen.presenter.stats.heaviestSetDate == day(0))
    }

    /// At the same top weight, more reps is the better set — whichever session or position it came
    /// in. The first set at that weight used to win, so a later 100 × 5 read as 100 × 3.
    @Test("Test At Equal Weight The Set With More Reps Is The Heaviest")
    func testAtEqualWeightTheSetWithMoreRepsIsTheHeaviest() {
        let screen = makeScreen(sessions: [
            session(id: "s1", on: day(0), sets: [set(1, reps: 3, weightKg: 100)]),
            session(id: "s2", on: day(7), sets: [set(1, reps: 4, weightKg: 100), set(2, reps: 5, weightKg: 100)])
        ])

        screen.presenter.onViewAppear(delegate: ExerciseModelDetailDelegate(exerciseModel: exerciseModel()))

        #expect(screen.presenter.stats.heaviestSetKg == 100)
        #expect(screen.presenter.stats.repsAtHeaviestSet == 5)
        #expect(screen.presenter.stats.heaviestSetDate == day(7))
    }

    // MARK: - Units

    /// The exercise's own unit preference is what the screen is drawn in. It is read for the
    /// exercise being shown, not for whatever was open last.
    @Test("Test The Screen Is Drawn In The Exercises Own Unit")
    func testTheScreenIsDrawnInTheExercisesOwnUnit() {
        let screen = makeScreen(weightUnit: .pounds)

        screen.presenter.onViewAppear(delegate: ExerciseModelDetailDelegate(exerciseModel: exerciseModel()))

        #expect(screen.interactor.preferenceReads == ["bench"])
        #expect(screen.presenter.weightUnit == .pounds)
    }

    /// A user logging in pounds sees pounds: 100 kg is 220.5 lb, not 100 lb under a pound label.
    @Test("Test Weights Are Converted Into The Exercises Unit")
    func testWeightsAreConvertedIntoTheExercisesUnit() {
        let screen = makeScreen(
            sessions: [session(id: "s1", on: day(0), sets: [set(1, reps: 5, weightKg: 100)])],
            weightUnit: .pounds
        )

        screen.presenter.onViewAppear(delegate: ExerciseModelDetailDelegate(exerciseModel: exerciseModel()))

        #expect(screen.presenter.formattedWeight(100) == Format.weight(kg: 100, unit: ExerciseWeightUnit.pounds))
        #expect(screen.presenter.formattedWeight(100).hasPrefix(220.5.formatted()))
    }

    /// A user logging in kilograms sees the stored figure untouched — converting a kilogram weight
    /// into kilograms twice would be the same mistake in the other direction.
    @Test("Test Kilogram Weights Are Not Converted")
    func testKilogramWeightsAreNotConverted() {
        let screen = makeScreen(
            sessions: [session(id: "s1", on: day(0), sets: [set(1, reps: 5, weightKg: 100)])],
            weightUnit: .kilograms
        )

        screen.presenter.onViewAppear(delegate: ExerciseModelDetailDelegate(exerciseModel: exerciseModel()))

        #expect(screen.presenter.formattedWeight(100) == Format.weight(kg: 100, unit: ExerciseWeightUnit.kilograms))
        #expect(screen.presenter.formattedWeight(100).hasPrefix(100.formatted()))
    }

    // MARK: - The chart

    /// A point per time it was done, oldest first, however the sessions arrive.
    @Test("Test The Chart Has A Point Per Time Oldest First")
    func testTheChartHasAPointPerTimeOldestFirst() throws {
        let screen = makeScreen(sessions: [
            session(id: "s2", on: day(14), sets: [set(1, reps: 1, weightKg: 110)]),
            session(id: "s1", on: day(0), sets: [set(1, reps: 1, weightKg: 100)])
        ])

        screen.presenter.onViewAppear(delegate: ExerciseModelDetailDelegate(exerciseModel: exerciseModel()))

        let trend = try #require(screen.presenter.trend)
        #expect(trend.isWeighted)
        #expect(trend.points.map(\.date) == [day(0), day(14)])
        let change = try #require(trend.change(unit: "kg"))
        #expect(change.figure.hasPrefix("+"))
        #expect(change.detail == "kg in 2 weeks")
    }

    /// With no weight to it, the chart is of the reps done each time.
    @Test("Test Without A Weight The Chart Is Of Reps")
    func testWithoutAWeightTheChartIsOfReps() throws {
        let screen = makeScreen(sessions: [
            session(id: "s1", on: day(0), sets: [set(1, reps: 5, weightKg: nil), set(2, reps: 8, weightKg: nil)])
        ])

        screen.presenter.onViewAppear(delegate: ExerciseModelDetailDelegate(exerciseModel: exerciseModel()))

        let trend = try #require(screen.presenter.trend)
        #expect(!trend.isWeighted)
        #expect(trend.points.map(\.value) == [13])
        // One time, or two in the same week, is no change to speak of.
        #expect(trend.change(unit: "reps") == nil)
    }

    @Test("Test The Chart Covers The Last Half Year Of Doing It")
    func testTheChartCoversTheLastHalfYearOfDoingIt() {
        let screen = makeScreen(sessions: [0, 100, 300].map { session(id: "s\($0)", on: day($0), sets: [set(1)]) })

        screen.presenter.onViewAppear(delegate: ExerciseModelDetailDelegate(exerciseModel: exerciseModel()))

        #expect(screen.presenter.trend?.points.map(\.date) == [day(300)])
    }

    // MARK: - Records

    /// A record is a session that beat everything before it, so a heavy day followed by a lighter
    /// one leaves one record, not two.
    @Test("Test Only Sessions That Beat Everything Before Are Records")
    func testOnlySessionsThatBeatEverythingBeforeAreRecords() {
        let screen = makeScreen(sessions: [
            session(id: "s1", on: day(0), sets: [set(1, reps: 5, weightKg: 100)]),
            session(id: "s2", on: day(7), sets: [set(1, reps: 5, weightKg: 90)]),
            session(id: "s3", on: day(14), sets: [set(1, reps: 5, weightKg: 110)])
        ])

        screen.presenter.onViewAppear(delegate: ExerciseModelDetailDelegate(exerciseModel: exerciseModel()))

        // Newest first, so the standing record reads at the top.
        #expect(screen.presenter.oneRMRecords.map(\.sessionId) == ["s3", "s1"])
    }

    /// Equalling an earlier best is not a record — otherwise every repeat of the same session would
    /// add another row.
    @Test("Test Equalling A Best Is Not A New Record")
    func testEquallingABestIsNotANewRecord() {
        let screen = makeScreen(sessions: [
            session(id: "s1", on: day(0), sets: [set(1, reps: 5, weightKg: 100)]),
            session(id: "s2", on: day(7), sets: [set(1, reps: 5, weightKg: 100)])
        ])

        screen.presenter.onViewAppear(delegate: ExerciseModelDetailDelegate(exerciseModel: exerciseModel()))

        #expect(screen.presenter.oneRMRecords.map(\.sessionId) == ["s1"])
    }

    /// More reps at the same weight is a better set, so it counts as a record even though nothing
    /// heavier was lifted.
    @Test("Test More Reps At The Same Weight Is A Record")
    func testMoreRepsAtTheSameWeightIsARecord() {
        let screen = makeScreen(sessions: [
            session(id: "s1", on: day(0), sets: [set(1, reps: 5, weightKg: 100)]),
            session(id: "s2", on: day(7), sets: [set(1, reps: 8, weightKg: 100)])
        ])

        screen.presenter.onViewAppear(delegate: ExerciseModelDetailDelegate(exerciseModel: exerciseModel()))

        #expect(screen.presenter.oneRMRecords.map(\.sessionId) == ["s2", "s1"])
    }

    // MARK: - The history list

    @Test("Test The History Reads Newest First")
    func testTheHistoryReadsNewestFirst() {
        let screen = makeScreen(sessions: [
            session(id: "s1", on: day(0), sets: [set(1)]),
            session(id: "s3", on: day(14), sets: [set(1)]),
            session(id: "s2", on: day(7), sets: [set(1)])
        ])

        screen.presenter.onViewAppear(delegate: ExerciseModelDetailDelegate(exerciseModel: exerciseModel()))

        #expect(screen.presenter.stats.mostRecentFirst.map(\.sessionId) == ["s3", "s2", "s1"])
    }

    @Test("Test Four Times Show Until More Are Asked For")
    func testFourTimesShowUntilMoreAreAskedFor() {
        let screen = makeScreen(sessions: (0..<6).map { session(id: "s\($0)", on: day($0), sets: [set(1)]) })

        screen.presenter.onViewAppear(delegate: ExerciseModelDetailDelegate(exerciseModel: exerciseModel()))

        #expect(screen.presenter.times.map(\.sessionId) == ["s5", "s4", "s3", "s2"])
        #expect(screen.presenter.hasMoreTimes)
        screen.presenter.showsAllTimes = true
        #expect(screen.presenter.times.count == 6)
        #expect(!screen.presenter.hasMoreTimes)
    }

    /// The first time beats nothing, so it isn't marked as a record.
    @Test("Test The First Time Is Not A Record")
    func testTheFirstTimeIsNotARecord() {
        let screen = makeScreen(sessions: [
            session(id: "s1", on: day(0), sets: [set(1, weightKg: 100)]),
            session(id: "s2", on: day(7), sets: [set(1, weightKg: 110)])
        ])

        screen.presenter.onViewAppear(delegate: ExerciseModelDetailDelegate(exerciseModel: exerciseModel()))

        #expect(screen.presenter.recordSessionIds == ["s2"])
    }
}

// MARK: - What comes next

extension ExerciseModelDetailPresenterTests {

    private func template(_ name: String, exercise: ExerciseModel) -> WorkoutTemplateModel {
        WorkoutTemplateModel(
            id: name.lowercased(), authorId: "user-1", name: name,
            exercises: [WorkoutTemplateExercise(exercise: exercise, setRestTimers: false)]
        )
    }

    @Test("Test The Plan's Next Workout With It Comes First")
    func testThePlansNextWorkoutWithItComesFirst() async {
        let bench = exerciseModel()
        let screen = makeScreen(sessions: [session(id: "s1", on: day(0), sets: [set(1, reps: 5, weightKg: 100)])])
        screen.interactor.activeMesocycleRun = MesocycleSchedule.Run(
            mesocycle: Mesocycle(
                id: "plan", authorId: "user-1", name: "Plan", icon: "dumbbell", colour: "#FF0000", numMicrocycles: 4,
                workoutTemplates: [template("Legs", exercise: exerciseModel(id: "squat")), template("Push", exercise: bench)], dateCreated: start
            ),
            startedAt: day(1)
        )
        screen.interactor.planned = session(id: "next", on: day(8), sets: [set(1, reps: 6, weightKg: 100, completed: false)], finished: false)

        await screen.presenter.onNextTask(exercise: bench)

        #expect(screen.presenter.next == NextTarget(
            planned: session(id: "next", on: day(8), sets: [set(1, reps: 6, weightKg: 100)]).exercises[0],
            last: session(id: "s1", on: day(0), sets: [set(1, reps: 5, weightKg: 100)]).exercises[0],
            preference: ExerciseUnitPreference(exerciseModelId: "bench", weightUnit: .kilograms)
        ))
        #expect(screen.presenter.next?.change == "1 rep up")

        screen.presenter.onNextWorkoutPressed()
        #expect(screen.router.workouts.map(\.workoutTemplate.id) == ["push"])
        // Legs comes before it, so this one is to read, not to start.
        #expect(screen.router.workouts.map(\.allowsStart) == [false])
    }

    @Test("Test An Exercise In No Workout Has Nothing Next")
    func testAnExerciseInNoWorkoutHasNothingNext() async {
        let screen = makeScreen(sessions: [session(id: "s1", on: day(0), sets: [set(1)])])

        await screen.presenter.onNextTask(exercise: exerciseModel())
        screen.presenter.onNextWorkoutPressed()

        #expect(screen.presenter.next == nil)
        #expect(screen.router.workouts.isEmpty)
        #expect(screen.interactor.trackedEventNames.isEmpty)
    }
}
