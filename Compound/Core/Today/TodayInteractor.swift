//
//  TodayInteractor.swift
//  Compound
//

import Foundation

@MainActor
protocol TodayInteractor: ReminderOfferInteractor, TrainingHabitReading, RacePlanReading, SleepReading, WhatsNewReading, TipOffering {
    var userId: String? { get }
    var userImageUrl: String? { get }
    var currentUser: UserModel? { get }
    var activeMesocycle: Mesocycle? { get }
    var activeMesocycleRun: MesocycleSchedule.Run? { get }
    /// A block that is done and waits for what comes next.
    var endedBlock: EndedBlock? { get }
    var workoutSessions: [WorkoutSessionModel] { get }
    var activeSession: WorkoutSessionModel? { get }
    var draftMeal: MealLogModel? { get }
    var bodyMeasurements: [BodyMeasurementEntry] { get }
    var checkInState: CheckInState { get }
    func startBlankWorkout() async throws
    func deleteActiveSession() throws
    func deleteDraftMeal() throws
    func getDailyTotals(dayKey: String) throws -> DailyMacroTarget
    func markCheckInSkipped(weekStart: Date) async throws
    var currentDietPlan: DietPlan? { get }
    var openLoggingBreak: LoggingBreak? { get }
    func endLoggingBreak() async throws

    // MARK: - A day of food that looks short
    var nutritionStrategySettings: NutritionStrategySettings { get }
    var foodDays: FoodDays { get }
    func saveNutritionDayAnnotations(_ annotations: [NutritionDayAnnotation]) async throws
    func saveMeal(_ meal: MealLogModel) async throws
    func deleteMealAndSync(id: String, dayKey: String, authorId: String) async throws

    // MARK: - The training days
    func moveTrainingToTomorrow() async
    /// What became of last week, until it is told.
    func weekNote(now: Date) -> WeekNote?
    func markWeekNoteTold(_ note: WeekNote)

    // MARK: - Setting up
    /// What was picked on the first screen, once.
    func takeFirstLog() -> FirstLog?
    func saveOnboardingComplete() async throws
    var isTrainingOnly: Bool { get }
    func setTrainingOnly(_ isOn: Bool) async

    // MARK: - Checklist
    var userMeals: [MealLogModel] { get }
    var currentGoal: WeightGoal? { get }
    var isCurrentGoalReached: Bool { get }
    var stepsHistory: [StepsModel] { get }
    func syncStepsFromHealthKit(fromScratch: Bool) async
    func canRequestHealthDataAuthorisation() -> Bool
    func requestHealthKitAuthorisation(for scope: HealthDataScope) async throws
    var analyticsSettings: AnalyticsSettings { get }
    func saveAnalyticsSettings(_ settings: AnalyticsSettings) async throws

    // MARK: - Getting started and friends
    var stravaIsConnected: Bool { get }
    var followingWorkoutSessions: [WorkoutSessionModel] { get }
    var followingUsers: [UserModel] { get }
}

extension TodayInteractor {
    var isCurrentGoalReached: Bool {
        currentGoal.map { $0.status == .active && $0.isReached(weighIns: bodyMeasurements) } ?? false
    }
}

extension CoreInteractor: TodayInteractor { }
