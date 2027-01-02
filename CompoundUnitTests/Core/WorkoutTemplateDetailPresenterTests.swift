//
//  WorkoutTemplateDetailPresenterTests.swift
//  CompoundUnitTests
//
//  The template detail reads a mesocycle's day for the round it was opened on: its sets, what each exercise
//  starts at, the plan's own columns, and Start on that round's targets.
//

import Testing
import Foundation
@testable import Compound

@MainActor
struct WorkoutTemplateDetailPresenterTests {

    private func targets(_ count: Int, reps: ClosedRange<Int>? = 8...10, rir: Int? = nil) -> [SetTarget] {
        (1...count).map { SetTarget(setNumber: $0, minReps: reps?.lowerBound, maxReps: reps?.upperBound, rirTarget: rir) }
    }

    /// Two sets at RIR 2 in week 1, three at RIR 1 from week 2, four at RIR 0 from week 9.
    private func varied() -> WorkoutTemplateExercise {
        var exercise = WorkoutTemplateExercise(exercise: .mock, setTargets: targets(2, rir: 2), setRestTimers: false)
        exercise.setTargetsByMicrocycle = [
            MicrocycleSetTargets(fromMicrocycle: 9, setTargets: targets(4, rir: 0)),
            MicrocycleSetTargets(fromMicrocycle: 2, setTargets: targets(3, rir: 1))
        ]
        return exercise
    }

    // MARK: - Summaries

    @Test("Test A Summary Leaves Out What The Plan Does Not Set")
    func testASummaryLeavesOutWhatThePlanDoesNotSet() {
        #expect(WorkoutTemplateExercise.targetSummary(targets(1, reps: nil)) == "1 set")
        #expect(WorkoutTemplateExercise.targetSummary(targets(3, reps: 20...20)) == "3 sets · 20")
        let mixed = [SetTarget(setNumber: 1, minReps: 6, maxReps: 8, rirTarget: 2), SetTarget(setNumber: 2, minReps: 10, maxReps: 12, rirTarget: 0)]
        #expect(WorkoutTemplateExercise.targetSummary(mixed) == "2 sets · 6–12 · RIR 0–2")
    }

    @Test("Test The Variation Summary Lists Each Stretch Of Weeks")
    func testTheVariationSummaryListsEachStretchOfWeeks() {
        #expect(varied().variationSummary == "Week 1: 2 sets, 8–10, RIR 2 · Weeks 2–8: 3 sets, 8–10, RIR 1 · From week 9: 4 sets, 8–10, RIR 0")

        var twoStretches = WorkoutTemplateExercise(exercise: .mock, setTargets: targets(2), setRestTimers: false)
        twoStretches.setTargetsByMicrocycle = [MicrocycleSetTargets(fromMicrocycle: 2, setTargets: targets(3))]
        #expect(twoStretches.variationSummary == "Week 1: 2 sets, 8–10 · From week 2: 3 sets, 8–10")
    }

    @Test("Test Targets That Never Change Have No Variation Summary")
    func testTargetsThatNeverChangeHaveNoVariationSummary() {
        var exercise = WorkoutTemplateExercise(exercise: .mock, setTargets: targets(2), setRestTimers: false)
        #expect(exercise.variationSummary == nil)
        // An override from week 1 replaces the base; it is not a change during the block.
        exercise.setTargetsByMicrocycle = [MicrocycleSetTargets(fromMicrocycle: 1, setTargets: targets(3))]
        #expect(exercise.variationSummary == nil)
    }

    // MARK: - Plan fields

    @Test("Test Supersets Are Lettered In The Order They First Appear")
    func testSupersetsAreLetteredInTheOrderTheyFirstAppear() {
        let groups: [String?] = ["late", nil, "early", "late", "alone", "early"]
        let exercises = groups.map { group in
            var exercise = WorkoutTemplateExercise(exercise: .mock, setRestTimers: false)
            exercise.supersetGroupId = group
            return exercise
        }

        #expect(WorkoutTemplateExercise.supersetLetters(in: exercises) == ["late": "A", "early": "B"])
    }

    @Test("Test Alternatives Are Named From The Library And Unknown Ids Skipped")
    func testAlternativesAreNamedFromTheLibraryAndUnknownIdsSkipped() {
        let library = Array(ExerciseModel.mocks.prefix(3))
        var exercise = WorkoutTemplateExercise(exercise: .mock, setRestTimers: false)
        exercise.substituteExerciseIds = [library[2].id, "gone", library[1].id]

        #expect(exercise.alternativeNames(in: library) == [library[2].name, library[1].name])

        exercise.exercise = library[2]
        #expect(exercise.alternativeNames(in: library) == [library[1].name])
    }

    @Test("Test Only A Web Link Opens")
    func testOnlyAWebLinkOpens() {
        var exercise = WorkoutTemplateExercise(exercise: .mock, setRestTimers: false)
        #expect(exercise.planLink == nil)
        exercise.linkURL = " https://example.com/bench "
        #expect(exercise.planLink?.absoluteString == "https://example.com/bench")
        exercise.linkURL = "javascript:alert(1)"
        #expect(exercise.planLink == nil)
    }

    // MARK: - The screen

    private typealias Doubles = TrainingTemplateDetailPresenterTests

    private func makePresenter(library: [ExerciseModel] = []) -> (WorkoutTemplateDetailPresenter, Doubles.Interactor) {
        let interactor = Doubles.Interactor()
        interactor.allExercises = library
        return (WorkoutTemplateDetailPresenter(interactor: interactor, router: Doubles.Router()), interactor)
    }

    private func delegate(_ exercises: [WorkoutTemplateExercise], week: Int?) -> WorkoutTemplateDetailDelegate {
        WorkoutTemplateDetailDelegate(
            workoutTemplate: WorkoutTemplateModel(id: "push", authorId: "me", name: "Push", exercises: exercises),
            mesocycleId: week == nil ? nil : "program-1",
            onStartWorkoutPressed: nil,
            microcycleIndex: week
        )
    }

    @Test("Test The Screen Reads The Week It Was Opened On")
    func testTheScreenReadsTheWeekItWasOpenedOn() {
        let (presenter, _) = makePresenter()
        let exercise = varied()

        #expect(presenter.planned(delegate([exercise], week: 3)).plannedSets == 3)
        #expect(presenter.planned(delegate([exercise], week: nil)).plannedSets == 2)
        #expect(presenter.unitText(presenter.planned(delegate([exercise], week: 3))) == "sets, 1 exercise")
    }

    @Test("Test The Screen Names Alternatives And Letters Supersets")
    func testTheScreenNamesAlternativesAndLettersSupersets() {
        let library = Array(ExerciseModel.mocks.prefix(2))
        let (presenter, _) = makePresenter(library: library)
        var first = WorkoutTemplateExercise(exercise: .mock, setRestTimers: false)
        first.substituteExerciseIds = [library[1].id, "gone"]
        first.supersetGroupId = "g"
        var second = WorkoutTemplateExercise(exercise: .mock, setRestTimers: false)
        second.supersetGroupId = "g"

        #expect(presenter.alternativeNames(for: first) == [library[1].name])
        #expect(presenter.supersetLabels(in: [first, second]) == ["g": "Superset A"])
    }

    @Test("Test Start Runs The Week The Screen Was Opened On")
    func testStartRunsTheWeekTheScreenWasOpenedOn() async {
        let (presenter, interactor) = makePresenter()

        presenter.onStartWorkoutPressed(
            onStartWorkout: nil,
            workoutTemplate: WorkoutTemplateModel(id: "push", authorId: "me", name: "Push", exercises: [varied()]),
            mesocycleId: "program-1",
            microcycleIndex: 3
        )

        #expect(await TestManagers.eventually { interactor.startedMicrocycles == [3] })
        #expect(interactor.startedIn == ["program-1"])
    }

    @Test("Test A Template On Its Own Starts On Its Base Targets")
    func testATemplateOnItsOwnStartsOnItsBaseTargets() async {
        let (presenter, interactor) = makePresenter()

        presenter.onStartWorkoutPressed(
            onStartWorkout: nil,
            workoutTemplate: WorkoutTemplateModel(id: "push", authorId: "me", name: "Push", exercises: [varied()]),
            mesocycleId: nil
        )

        #expect(await TestManagers.eventually { interactor.startedMicrocycles == [nil] })
    }

    // MARK: - What to lift

    private func session(_ sets: [(kg: Double, reps: Int)], logged: Bool) -> WorkoutSessionModel {
        let date = TrainingTabFixture.date(day: 9)
        return WorkoutSessionModel(
            id: logged ? "last" : "next", authorId: "me", name: "Push", dateCreated: date, endedAt: logged ? date : nil,
            exercises: [WorkoutExerciseModel(
                id: "exercise", authorId: "me", templateId: ExerciseModel.mock.id, name: "Bench Press", trackingMode: .weightReps, index: 1,
                sets: sets.enumerated().map { index, set in
                    WorkoutSetModel(
                        id: "set-\(index)", authorId: "me", index: index + 1, reps: set.reps, weightKg: set.kg, isWarmup: false,
                        completedAt: logged ? date : nil, dateCreated: date
                    )
                }
            )]
        )
    }

    @Test("Test Each Exercise Shows What It Starts At And The Change")
    func testEachExerciseShowsWhatItStartsAtAndTheChange() async {
        let (presenter, interactor) = makePresenter()
        interactor.workoutSessions = [session([(60, 10)], logged: true)]
        interactor.planned = session([(60, 11), (60, 11)], logged: false)
        let page = delegate([varied()], week: nil)

        await presenter.onTargetsTask(delegate: page)

        #expect(presenter.target(at: 0)?.figure == "60 kg × 11")
        #expect(presenter.detail(of: page.workoutTemplate.exercises[0], at: 0) == "2 sets, 1 rep up")
        #expect(presenter.target(at: 1) == nil)
    }

    /// The first time there is nothing to compare with, so the plan's own reps are shown.
    @Test("Test The First Time Shows The Plan's Reps")
    func testTheFirstTimeShowsThePlansReps() async {
        let (presenter, interactor) = makePresenter()
        interactor.planned = session([(60, 8)], logged: false)
        let page = delegate([varied()], week: nil)

        await presenter.onTargetsTask(delegate: page)

        #expect(presenter.target(at: 0)?.change == nil)
        #expect(presenter.detail(of: page.workoutTemplate.exercises[0], at: 0) == "2 sets, 8–10, RIR 2")
    }

    @Test("Test The Page Works When The Targets Can't Be Worked Out")
    func testThePageWorksWhenTheTargetsCannotBeWorkedOut() async {
        let (presenter, interactor) = makePresenter()

        await presenter.onTargetsTask(delegate: delegate([varied()], week: nil))

        #expect(presenter.targets.isEmpty)
        #expect(interactor.trackedEventNames == ["WorkoutTemplateDetailView_LoadTargets_Fail"])
    }

    @Test("Test The Change Compares The First Working Set With Last Time")
    func testTheChangeComparesTheFirstWorkingSetWithLastTime() {
        func change(from last: (Double, Int), to next: (Double, Int)) -> String? {
            NextTarget(
                planned: session([next], logged: false).exercises[0],
                last: session([last], logged: true).exercises[0],
                preference: ExerciseUnitPreference(exerciseModelId: "bench", weightUnit: .kilograms)
            ).change
        }

        #expect(change(from: (60, 10), to: (62.5, 8)) == "2.5 kg up")
        #expect(change(from: (60, 10), to: (55, 10)) == "5 kg lighter")
        #expect(change(from: (60, 10), to: (60, 10)) == "same again")
        #expect(change(from: (60, 10), to: (60, 12)) == "2 reps up")
        #expect(change(from: (60, 10), to: (60, 8)) == "2 fewer reps")
    }

    @Test("A lighter workout says only what came off")
    func lighterCut() {
        func text(_ sets: [(kg: Double, reps: Int)], rounding: @escaping (Double) -> Double) -> String? {
            let whole = session(sets, logged: false)
            var lighter = whole
            lighter.applyDeload { _ in rounding }
            return WorkoutTemplateDetailPresenter.LighterCut(from: whole.exercises, to: lighter.exercises).text
        }
        let any: (Double) -> Double = { $0 }
        let onlyOne: (Double) -> Double = { _ in 20 }

        #expect(text([(100, 8), (100, 8)], rounding: any) == "Half the sets and 10% less weight. Warm-ups stay.")
        #expect(text([(20, 8), (20, 8)], rounding: onlyOne) == "Half the sets. Warm-ups stay.")
        #expect(text([(100, 8)], rounding: any) == "10% less weight. Warm-ups stay.")
        #expect(text([(20, 8)], rounding: onlyOne) == nil)
    }

    @Test("An exercise on a lighter day says what it was, and no set count that stayed")
    func wholeSets() {
        let whole = WorkoutTemplateDetailPresenter.WholeSets(sets: 4, weight: "100 kg")
        #expect(whole.text(now: 2) == "was 4 at 100 kg")
        #expect(whole.text(now: 4) == "was 100 kg")
        #expect(WorkoutTemplateDetailPresenter.WholeSets(sets: 4, weight: nil).text(now: 2) == "was 4")
        #expect(WorkoutTemplateDetailPresenter.WholeSets(sets: 1, weight: nil).text(now: 1) == nil)
    }

    @Test("Test The Plan's Lines Say What Is Set And Nothing Else")
    func testThePlansLinesSayWhatIsSetAndNothingElse() {
        let (presenter, _) = makePresenter()
        let plain = WorkoutTemplateExercise(exercise: .mock, setTargets: targets(2), setRestTimers: false)
        var full = plain
        full.supersetGroupId = "g"
        full.notes = "  Pause at the bottom.  "

        #expect(presenter.planLines(for: plain, supersets: [:]).isEmpty)
        #expect(presenter.planLines(for: full, supersets: ["g": "Superset A"]) == ["Superset A", "Pause at the bottom."])
    }
}
