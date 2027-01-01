//
//  PlanEditorSpies.swift
//  CompoundUnitTests
//
//  The plan editor's screens share an interactor and a router, so their tests share these.
//

import Foundation
import SwiftUI
@testable import Compound

@MainActor
final class SpyPlanInteractor: SpyGlobalInteractor, PlanEditorInteractor {
    struct Failure: Error { }

    var userId: String? = "me"
    var activeMesocycle: Mesocycle?
    var startedAt = Date(timeIntervalSince1970: 1_790_000_000)
    var workoutSessions: [WorkoutSessionModel] = []
    var allExercises: [ExerciseModel] = []
    var userWorkoutTemplates: [WorkoutTemplateModel] = []
    var mesocycles: [Mesocycle] = []
    var currentGoal: WeightGoal?
    var saveFails = false
    private(set) var saved: [Mesocycle] = []
    private(set) var started: [String] = []
    private(set) var deleted: [String] = []
    var drafts: [String: PlanDraft] = [:]
    var versions: [String: PlanVersion] = [:]

    var activeMesocycleRun: MesocycleSchedule.Run? {
        activeMesocycle.map { MesocycleSchedule.Run(mesocycle: $0, startedAt: startedAt) }
    }

    func planDraft(planId: String) -> PlanDraft? { drafts[planId] }
    func keepPlanDraft(_ draft: PlanDraft?, planId: String) { drafts[planId] = draft }
    func planVersion(planId: String) -> PlanVersion? { versions[planId] }
    func keepPlanVersion(_ version: PlanVersion?, planId: String) { versions[planId] = version }
    var gymProfiles: [GymProfileModel] = []
    var favouriteGymProfile: GymProfileModel?
    var standIns: [StandIn] = []
    func keepStandIns(_ new: [StandIn]) { standIns = new.reduce(standIns) { StandIns.adding($1, to: $0) } }
    func dropStandIns(_ ids: [String]) { standIns.removeAll { ids.contains($0.id) } }
    func setActiveMesocycle(mesocycleId: String) async throws { started.append(mesocycleId) }
    func deleteMesocycle(mesocycleId: String) async throws { deleted.append(mesocycleId) }

    // The programs it is in.
    var macrocycles: [Macrocycle] = []
    var endedBlock: EndedBlock?
    private(set) var renamed: [String] = []
    private(set) var deletedPrograms: [String] = []
    private(set) var putBack = 0
    var currentMacrocycle: Macrocycle? { macrocycles.first(where: \.isFollowed) }
    var programSnapshot: ProgramSnapshot { ProgramSnapshot(macrocycles: macrocycles, activeMesocycleId: activeMesocycle?.id) }
    func putBackPrograms(_ before: ProgramSnapshot) async throws {
        putBack += 1
        macrocycles = before.macrocycles
    }
    func saveMacrocycle(_ macrocycle: Macrocycle) async throws {
        if saveFails { throw Failure() }
        macrocycles = macrocycles.filter { $0.id != macrocycle.id } + [macrocycle]
    }
    func renameBlock(_ mesocycleId: String, to name: String) async throws {
        if saveFails { throw Failure() }
        renamed.append(name)
    }
    func programOfBlock(_ mesocycle: Mesocycle) async throws -> Macrocycle {
        let program = Macrocycle(id: "program", authorId: "me", name: mesocycle.name, mesocycleIds: [mesocycle.id], status: .notStarted)
        macrocycles.append(program)
        return program
    }
    func deleteProgram(_ macrocycle: Macrocycle) async throws { deletedPrograms.append(macrocycle.id) }

    func saveMesocycle(mesocycle: Mesocycle) async throws {
        if saveFails { throw Failure() }
        saved.append(mesocycle)
        if activeMesocycle?.id == mesocycle.id { activeMesocycle = mesocycle }
    }
}

@MainActor
final class SpyPlanRouter: SpyScreenRouter, PlanEditorRouter {
    private(set) var workouts: [PlanWorkoutDelegate] = []
    private(set) var exercises: [PlanExerciseDelegate] = []
    private(set) var swaps: [PlanExerciseDelegate] = []
    private(set) var pickers: [ExercisesPickerDelegate] = []
    private(set) var setTargets: [SetTargetDelegate] = []
    private(set) var renames: [RenameWorkoutTemplateModelDelegate] = []
    private(set) var names: [PlanNameDelegate] = []
    private(set) var rounds: [PlanExerciseDelegate] = []

    func showPlanWorkoutView(delegate: PlanWorkoutDelegate) { workouts.append(delegate) }
    func showPlanExerciseView(delegate: PlanExerciseDelegate) { exercises.append(delegate) }
    func showPlanSwapView(delegate: PlanExerciseDelegate) { swaps.append(delegate) }
    func showPlanChangesView(delegate: PlanEditorDelegate) { record("changes") }
    func showPlanLengthView(delegate: PlanEditorDelegate) { record("length") }
    func showPlanAddDayView(delegate: PlanEditorDelegate) { record("addDay") }
    func showExercisesPickerView(delegate: ExercisesPickerDelegate) { pickers.append(delegate) }
    func showSwapExercisePickerView(delegate: SwapExerciseDelegate, onSelect: @escaping (ExerciseModel) -> Void) { record("exercisePicker") }
    func showSetTargetView(delegate: SetTargetDelegate) { setTargets.append(delegate) }
    func showRenameWorkoutTemplateModelView(delegate: RenameWorkoutTemplateModelDelegate) { renames.append(delegate) }
    func showPlanNameView(delegate: PlanNameDelegate) { names.append(delegate) }
    func showPlanRoundsView(delegate: PlanExerciseDelegate) { rounds.append(delegate) }
    func showPlanGymView(delegate: PlanGymDelegate) { record("gym") }
    func showPlanTimeView(delegate: PlanWorkoutDelegate) { record("time") }
    func showPlanGapsView(delegate: PlanEditorDelegate) { record("gaps") }
    func showShareToFollowerView(delegate: ShareToFollowerDelegate) { record("share") }

    private(set) var starts: [ProgramStartDelegate] = []
    private(set) var newPrograms: [NewProgramDelegate] = []
    private(set) var workoutDetails: [WorkoutTemplateDetailDelegate] = []
    func showProgramStartView(delegate: ProgramStartDelegate) { starts.append(delegate) }
    func showNewProgramView(delegate: NewProgramDelegate) { newPrograms.append(delegate) }
    func showWorkoutTemplateDetailView(delegate: WorkoutTemplateDetailDelegate) { workoutDetails.append(delegate) }
    func showWorkoutTrackerView() { record("tracker") }
    func showBlockEndView() { record("blockEnd") }
    func dismissScreen() { record("back") }
}

/// Plans to edit: three workouts, "push", "pull" and "legs", of two exercises at 3 × 8–12 each.
@MainActor
enum PlanFixtures {

    static func exercise(_ id: String, muscles: [Muscles: MuscleTargetType] = [.chest: .primary]) -> ExerciseModel {
        ExerciseModel(
            id: id, authorId: "me", name: id.capitalized, trackableMetrics: [.weight, .reps], type: nil, laterality: nil,
            muscleGroups: muscles, isBodyweight: false, rangeOfMotion: 3, stability: 3, bodyWeightContribution: 0, alternateNames: []
        )
    }

    static func targets(_ sets: Int, _ reps: ClosedRange<Int> = 8...12, left: Int? = 2) -> [SetTarget] {
        (1...sets).map { SetTarget(setNumber: $0, minReps: reps.lowerBound, maxReps: reps.upperBound, rirTarget: left) }
    }

    static func slot(_ id: String, sets: Int = 3) -> WorkoutTemplateExercise {
        WorkoutTemplateExercise(id: id, exercise: exercise(id), setTargets: targets(sets), setRestTimers: false)
    }

    static func day(_ id: String, _ slots: [WorkoutTemplateExercise], created: Date = Date(timeIntervalSince1970: 0)) -> WorkoutTemplateModel {
        WorkoutTemplateModel(id: id, authorId: "me", name: id.capitalized, dateCreated: created, exercises: slots)
    }

    static func plan(rounds: Int = 6) -> Mesocycle {
        Mesocycle(
            id: "plan", authorId: "me", name: "Block", icon: "flag", colour: "#FF0000", numMicrocycles: rounds,
            workoutTemplates: [
                day("push", [slot("bench"), slot("press")]),
                day("pull", [slot("row"), slot("curl")]),
                day("legs", [slot("squat"), slot("lunge")])
            ]
        )
    }

    /// `rounds` whole rounds done, one workout a day.
    static func sessions(rounds: Int, of plan: Mesocycle, from start: Date) -> [WorkoutSessionModel] {
        (0..<rounds).flatMap { round in
            plan.workoutTemplates.enumerated().map { place, day in
                let date = start.addingTimeInterval(Double(round * plan.workoutTemplates.count + place + 1) * 86_400)
                return WorkoutSessionModel(
                    id: "\(round)-\(day.id)", authorId: "me", name: day.name, workoutTemplateId: day.id, mesocycleId: plan.id,
                    dateCreated: date, endedAt: date.addingTimeInterval(2_400), exercises: []
                )
            }
        }
    }

    static func editor(_ interactor: SpyPlanInteractor, _ plan: Mesocycle? = nil, isNew: Bool = false) -> PlanEditor {
        PlanEditor(interactor: interactor, plan: plan ?? self.plan(), isNew: isNew)
    }

    /// Followed, with two rounds done, so round 3 is under way.
    static func followed() -> SpyPlanInteractor {
        let interactor = SpyPlanInteractor()
        let plan = plan()
        interactor.activeMesocycle = plan
        interactor.workoutSessions = sessions(rounds: 2, of: plan, from: interactor.startedAt)
        return interactor
    }
}
