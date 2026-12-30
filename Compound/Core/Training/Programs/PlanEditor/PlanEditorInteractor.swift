import SwiftUI

/// What the plan editor's screens need. They all work on one `PlanEditor`, so they share it.
@MainActor
protocol PlanEditorInteractor: GlobalInteractor {
    var userId: String? { get }
    var activeMesocycle: Mesocycle? { get }
    var mesocycles: [Mesocycle] { get }
    var currentGoal: WeightGoal? { get }
    var activeMesocycleRun: MesocycleSchedule.Run? { get }
    var workoutSessions: [WorkoutSessionModel] { get }
    var allExercises: [ExerciseModel] { get }
    var userWorkoutTemplates: [WorkoutTemplateModel] { get }
    func planDraft(planId: String) -> PlanDraft?
    func keepPlanDraft(_ draft: PlanDraft?, planId: String)
    func planVersion(planId: String) -> PlanVersion?
    func keepPlanVersion(_ version: PlanVersion?, planId: String)
    var gymProfiles: [GymProfileModel] { get }
    var favouriteGymProfile: GymProfileModel? { get }
    var standIns: [StandIn] { get }
    func keepStandIns(_ new: [StandIn])
    func dropStandIns(_ ids: [String])
    func setActiveMesocycle(mesocycleId: String) async throws
    func saveMesocycle(mesocycle: Mesocycle) async throws
    func deleteMesocycle(mesocycleId: String) async throws
}

extension CoreInteractor: PlanEditorInteractor { }
