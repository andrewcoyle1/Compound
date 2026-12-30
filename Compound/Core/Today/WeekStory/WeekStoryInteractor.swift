//
//  WeekStoryInteractor.swift
//  Compound
//

import Foundation

@MainActor
protocol WeekStoryInteractor: GlobalInteractor {
    // MARK: - The logs
    var currentUser: UserModel? { get }
    var workoutSessions: [WorkoutSessionModel] { get }
    var bodyMeasurements: [BodyMeasurementEntry] { get }
    var userMeals: [MealLogModel] { get }
    var allExercises: [ExerciseModel] { get }
    var stravaImportedActivities: [StravaImportedActivity] { get }

    // MARK: - The target
    var currentDietPlan: DietPlan? { get }
    var currentGoal: WeightGoal? { get }
    var nutritionStrategySettings: NutritionStrategySettings { get }
    var currentExpenditure: ExpenditureEstimate { get }
    var targetProposal: TargetProposal? { get }
    /// What the plan would be if the proposal were accepted. Nil without one.
    var proposedDietPlan: DietPlan? { get }
    var adherenceNote: AdherenceNote? { get }
    func acceptTargetProposal() async throws

    // MARK: - The answers
    func nutritionDayAnnotation(dayKey: String) -> NutritionDayAnnotation?
    func saveNutritionDayAnnotations(_ annotations: [NutritionDayAnnotation]) async throws
    func saveBodyMeasurement(bodyMeasurement: BodyMeasurementEntry) async throws
    func updateWeight(userId: String, weight: Double, weightUnitPreference: WeightUnitPreference) async throws
    var openLoggingBreak: LoggingBreak? { get }
    func startLoggingBreak() async throws
    func endLoggingBreak() async throws
    func markCheckInCompleted(weekStart: Date) async throws
}

extension CoreInteractor: WeekStoryInteractor {

    var stravaImportedActivities: [StravaImportedActivity] { stravaManager.importedActivities }

    /// The same plan `acceptTargetProposal()` saves.
    var proposedDietPlan: DietPlan? {
        guard let proposal = targetProposal, let plan = currentDietPlan else { return nil }
        return nutritionManager.computeDietPlan(
            user: currentUser,
            delegate: DietPlanDelegate(plan: plan),
            mesocycle: activeMesocycle,
            expenditureKcal: proposal.expenditureKcal,
            targetKcal: proposal.proposedTargetKcal
        )
    }
}
