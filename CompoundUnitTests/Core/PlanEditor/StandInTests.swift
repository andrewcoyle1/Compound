//
//  StandInTests.swift
//  CompoundUnitTests
//

import Foundation
import Testing
@testable import Compound

/// Exercises that stand in for others at one gym, in one round, or until a machine is mended.
@MainActor
struct StandInTests {

    private let library = ["bench", "press", "dip", "fly"].map { PlanFixtures.exercise($0) }
    private let day = PlanFixtures.day("push", [PlanFixtures.slot("bench"), PlanFixtures.slot("press")])
    private let now = Date(timeIntervalSince1970: 1_790_000_000)

    private func trained(_ standIns: [StandIn], plan: String? = "plan", round: Int? = 3, gym: String? = "home") -> [String] {
        StandIns.applied(standIns, to: day, at: TrainingPlace(planId: plan, round: round, gymId: gym, now: now), library: library).exercises.map(\.exercise.id)
    }

    @Test func aRoundsSwapHoldsInThatRoundOfThatPlanOnly() {
        let swap = StandIn(exerciseId: "bench", replacementId: "dip", planId: "plan", slotId: "bench", round: 3)
        #expect(trained([swap]) == ["dip", "press"])
        #expect(trained([swap], round: 4) == ["bench", "press"])
        #expect(trained([swap], plan: "other") == ["bench", "press"])
        #expect(trained([swap], plan: nil, round: nil) == ["bench", "press"])
    }

    @Test func aGymsSwapHoldsThereOnly() {
        let swap = StandIn(exerciseId: "press", replacementId: "fly", planId: "plan", slotId: "press", gymId: "hotel")
        #expect(trained([swap]) == ["bench", "press"])
        #expect(trained([swap], gym: "hotel") == ["bench", "fly"])
    }

    /// The machine is broken whatever the plan had in mind, and what the plan swapped in may be the broken one.
    @Test func aRepairWinsAndReachesWhatThePlanSwappedIn() {
        let round = StandIn(exerciseId: "bench", replacementId: "dip", planId: "plan", slotId: "bench", round: 3)
        let repair = StandIn(exerciseId: "bench", replacementId: "fly", gymId: "home")
        #expect(trained([round, repair]) == ["fly", "press"])
        let dipsBroken = StandIn(exerciseId: "dip", replacementId: "fly", gymId: "home")
        #expect(trained([round, dipsBroken]) == ["fly", "press"])
    }

    @Test func oneThatIsOverOrGoneFromTheLibraryDoesNothing() {
        let over = StandIn(exerciseId: "bench", replacementId: "dip", until: now.addingTimeInterval(-60))
        let gone = StandIn(exerciseId: "press", replacementId: "deleted")
        #expect(trained([over, gone]) == ["bench", "press"])
        #expect(StandIns.current([over, gone], now: now).map(\.exerciseId) == ["press"])
    }

    /// The sets, the note and the rest are the plan's for that place.
    @Test func thePlanForThePlaceStays() throws {
        var slot = PlanFixtures.slot("bench", sets: 4)
        slot.notes = "Elbows in"
        slot.restSeconds = 90
        let template = PlanFixtures.day("push", [slot])
        let swap = StandIn(exerciseId: "bench", replacementId: "dip")
        let trained = try #require(StandIns.applied([swap], to: template, at: TrainingPlace(now: now), library: library).exercises.first)
        #expect(trained.id == "bench")
        #expect(trained.exercise.id == "dip")
        #expect(trained.setTargets.count == 4)
        #expect(trained.notes == "Elbows in")
        #expect(trained.restSeconds == 90)
        #expect(trained.substituteExerciseIds == ["bench"])
    }

    @Test func aNewSwapTakesThePlaceOfTheOneBefore() {
        let first = StandIn(exerciseId: "bench", replacementId: "dip", planId: "plan", slotId: "bench", round: 3)
        let second = StandIn(exerciseId: "bench", replacementId: "fly", planId: "plan", slotId: "bench", round: 3)
        let elsewhere = StandIn(exerciseId: "bench", replacementId: "fly", planId: "plan", slotId: "bench", round: 4)
        #expect(StandIns.adding(second, to: StandIns.adding(elsewhere, to: [first])).map(\.id) == [elsewhere.id, second.id])
    }

    @Test func theyAreKeptOnThePhoneByAccount() throws {
        let store = PlanEditStore.temporary()
        let swap = StandIn(exerciseId: "bench", replacementId: "dip", madeAt: now)
        try store.keep([swap], userId: "me")
        #expect(store.standIns(userId: "me") == [swap])
        #expect(store.standIns(userId: "other").isEmpty)
        try store.keep([], userId: "me")
        #expect(store.standIns(userId: "me").isEmpty)
    }
}

/// The plan editor's answers to a workout that is too long, a gym that lacks something, muscles left out,
/// and an exercise that is in two plans.
@MainActor
struct PlanOptionsTests {

    private let router = SpyPlanRouter()

    private func slot(_ id: String, _ muscle: Muscles, sets: Int = 3, equipment: String? = nil) -> WorkoutTemplateExercise {
        var exercise = PlanFixtures.exercise(id, muscles: [muscle: .primary])
        if let equipment { exercise.equipmentVariations = [EquipmentVariation(resistanceEquipment: [EquipmentRef(kind: .freeWeight, id: equipment)])] }
        return WorkoutTemplateExercise(id: id, exercise: exercise, setTargets: PlanFixtures.targets(sets), setRestTimers: false)
    }

    // MARK: - One round

    @Test func swappingForOneRoundLeavesThePlanAlone() throws {
        let interactor = PlanFixtures.followed()
        interactor.allExercises = ["bench", "press", "dip"].map { PlanFixtures.exercise($0) }
        let editor = PlanFixtures.editor(interactor)
        let presenter = PlanSwapPresenter(interactor: interactor, router: router, delegate: PlanExerciseDelegate(editor: editor, dayId: "push", slotId: "bench"))
        #expect(presenter.offersOneRound)
        presenter.lasting = .oneRound
        presenter.onSwapPressed()
        #expect(editor.changes.isEmpty)
        let kept = try #require(interactor.standIns.first)
        #expect(kept.replacementId == "dip")
        #expect(kept.round == 3)

        let workout = PlanWorkoutPresenter(interactor: interactor, router: router, delegate: PlanWorkoutDelegate(editor: editor, dayId: "push"))
        #expect(workout.standInName(workout.exercises[0]) == "Dip")
        workout.onDropStandInPressed(workout.exercises[0])
        #expect(interactor.standIns.isEmpty)
    }

    /// Another plan has no round under way to keep it to.
    @Test func aPlanNotFollowedIsSwappedForGood() {
        let interactor = SpyPlanInteractor()
        let editor = PlanFixtures.editor(interactor)
        let presenter = PlanSwapPresenter(interactor: interactor, router: router, delegate: PlanExerciseDelegate(editor: editor, dayId: "push", slotId: "bench"))
        #expect(!presenter.offersOneRound)
    }

    // MARK: - A gym

    @Test func aGymThatLacksSomethingGetsItsOwnExercises() throws {
        let interactor = PlanFixtures.followed()
        let gym = GymProfileModel(id: "hotel", authorId: "me", name: "Hotel")
        let odd = slot("odd", .chest, equipment: "no-gym-has-this")
        var plan = PlanFixtures.plan()
        plan.workoutTemplates[0].exercises.append(odd)
        interactor.allExercises = [odd.exercise] + ["bench", "press", "dip"].map { PlanFixtures.exercise($0) }
        let editor = PlanFixtures.editor(interactor, plan)

        let note = try #require(PlanGymNote.notes(for: plan.workoutTemplates[0], planId: "plan", gyms: [gym], usualId: nil, standIns: []).first)
        #expect(note.missing == 1)
        #expect(note.swapped == 0)

        let presenter = PlanGymPresenter(interactor: interactor, router: router, delegate: PlanGymDelegate(editor: editor, dayId: "push", gym: gym))
        #expect(presenter.picked.mapValues(\.id) == ["odd": "dip"])
        presenter.onUsePressed()
        #expect(interactor.standIns.map(\.gymId) == ["hotel"])
        #expect(presenter.hasKept)
        #expect(editor.changes.isEmpty)
        #expect(PlanGymNote.notes(for: plan.workoutTemplates[0], planId: "plan", gyms: [gym], usualId: nil, standIns: interactor.standIns).first?.swapped == 1)
        presenter.onStopPressed()
        #expect(interactor.standIns.isEmpty)
    }

    // MARK: - Too long

    @Test func aPairAndShorterRestsAndMovingGetTimeBack() throws {
        let long = PlanFixtures.day("long", [
            slot("bench", .chest), slot("press", .frontDelts), slot("curl", .biceps), slot("dip", .chest)
        ])
        var plan = PlanFixtures.plan()
        plan.workoutTemplates = [long, PlanFixtures.day("short", [slot("squat", .quads)])]
        let seconds = { (day: WorkoutTemplateModel) in PlanMinutes.seconds(of: day, saved: long, history: []) }
        let ways = PlanTime.ways(for: "long", in: plan, seconds: seconds)
        #expect(ways.map(\.way) == [.pair("curl", "dip"), .takeOut("dip"), .shorterRests, .move(["curl", "dip"], toDay: "short")])
        // Three pairs at a minute and a half; three sets, and six, at two and a half; twelve rests half a minute shorter.
        #expect(ways.map(\.minutes) == [5, 8, 6, 15])

        let moved = PlanTime.applying(ways[3].way, to: plan, dayId: "long")
        #expect(moved.workoutTemplates.map { $0.exercises.map(\.id) } == [["bench", "press"], ["squat", "curl", "dip"]])
    }

    @Test func theUsualTimeNeedsAFewWorkouts() {
        let start = Date(timeIntervalSince1970: 1_790_000_000)
        let sessions = [30, 45, 60].enumerated().map { place, minutes in
            let date = start.addingTimeInterval(Double(place) * 86_400)
            var session = TrainingTabFixture.session(id: "\(place)", name: "Push", on: date)
            session.endSession(at: date.addingTimeInterval(Double(minutes) * 60))
            return session
        }
        #expect(PlanTime.usualMinutes(Array(sessions.prefix(2))) == nil)
        #expect(PlanTime.usualMinutes(sessions) == 45)
    }

    // MARK: - Left out

    @Test func aPlanSaysWhatItLeavesOutUntilItIsMeant() throws {
        let defaults = TestManagers.scratchDefaults("plan-gaps")
        let interactor = PlanFixtures.followed()
        interactor.allExercises = [
            PlanFixtures.exercise("calf raise", muscles: [.calves: .primary]), PlanFixtures.exercise("crunch", muscles: [.abs: .primary])
        ]
        var plan = PlanFixtures.plan()
        plan.workoutTemplates = [
            PlanFixtures.day("upper", [slot("bench", .chest), slot("row", .lats), slot("raise", .sideDelts), slot("curl", .biceps), slot("push", .triceps)]),
            PlanFixtures.day("lower", [slot("squat", .quads), slot("curl2", .hamstrings), slot("thrust", .glutes)])
        ]
        let editor = PlanFixtures.editor(interactor, plan)
        #expect(MeantGaps(defaults: defaults).leftOut(of: plan) == [.calves, .abs])

        let presenter = PlanGapsPresenter(interactor: interactor, router: router, delegate: PlanEditorDelegate(editor: editor), defaults: defaults)
        #expect(presenter.fill?.exercise.id == "calf raise")
        #expect(presenter.fill?.dayId == "lower")
        presenter.onMainPressed()
        #expect(editor.day("lower")?.exercises.last?.setTargets.count == 3)
        #expect(presenter.picked == .abs)
        presenter.onMeantPressed()
        #expect(MeantGaps(defaults: defaults).leftOut(of: editor.plan).isEmpty)
    }

    // MARK: - In two plans

    @Test func aChangeCanGoToTheOtherPlanToo() async throws {
        let interactor = PlanFixtures.followed()
        let other = Mesocycle(
            id: "other", authorId: "me", name: "Upper Lower", icon: "flag", colour: "#FF0000",
            workoutTemplates: [PlanFixtures.day("upper", [WorkoutTemplateExercise(
                id: "there", exercise: PlanFixtures.exercise("bench"), setTargets: PlanFixtures.targets(3, 6...8), setRestTimers: false
            )])]
        )
        interactor.mesocycles = [PlanFixtures.plan(), other]
        let editor = PlanFixtures.editor(interactor)
        #expect(editor.twins.isEmpty)
        editor.edit(exercise: "bench", in: "push") { $0.setTargets = PlanFixtures.targets(4, 6...8) }
        let twin = try #require(editor.twins.first)
        #expect(twin.planName == "Upper Lower")

        editor.onTwinPressed(twin)
        try await editor.save()
        #expect(interactor.saved.map(\.id) == ["plan", "other"])
        #expect(interactor.saved.last?.workoutTemplates[0].exercises[0].setTargets.count == 4)
        try await editor.undoSave()
        #expect(interactor.saved.last?.workoutTemplates[0].exercises[0].setTargets.count == 3)
    }

    /// Left unpicked, the other plan is not touched.
    @Test func theOtherPlanStaysUnlessPicked() async throws {
        let interactor = PlanFixtures.followed()
        var other = PlanFixtures.plan()
        other = Mesocycle(id: "other", authorId: "me", name: "Other", icon: "flag", colour: "#FF0000", workoutTemplates: other.workoutTemplates)
        interactor.mesocycles = [other]
        let editor = PlanFixtures.editor(interactor)
        editor.edit(exercise: "bench", in: "push") { $0.setTargets = PlanFixtures.targets(5) }
        #expect(editor.twins.count == 1)
        try await editor.save()
        #expect(interactor.saved.map(\.id) == ["plan"])
    }
}
