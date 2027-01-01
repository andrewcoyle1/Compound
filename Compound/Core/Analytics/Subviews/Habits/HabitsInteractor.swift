import SwiftUI

@MainActor
protocol HabitsInteractor: GlobalInteractor {
    var userId: String? { get }
    var workoutSessions: [WorkoutSessionModel] { get }
    var bodyMeasurements: [BodyMeasurementEntry] { get }
    var foodDays: FoodDays { get }
    var weeklyStreak: WeeklyStreak { get }
    var trainingHabit: TrainingHabit? { get }
    var currentExpenditure: ExpenditureEstimate { get }
    var weighInReminder: WeighInReminder { get }
    var foodDayOff: Int? { get }
    var draftMeal: MealLogModel? { get }
    var analyticsSettings: AnalyticsSettings { get }
    func saveAnalyticsSettings(_ settings: AnalyticsSettings) async throws
    func saveNutritionDayAnnotations(_ annotations: [NutritionDayAnnotation]) async throws
}

extension CoreInteractor: HabitsInteractor { }

extension AnalyticsSettings {
    private static func hiddenId(_ habit: Habit) -> String { "habit_\(habit.rawValue)" }

    /// The habits taken off their screen, kept beside the hidden weight.
    func isHidden(_ habit: Habit) -> Bool { hiddenSectionIds.contains(Self.hiddenId(habit)) }

    mutating func setHidden(_ isHidden: Bool, _ habit: Habit) {
        hiddenSectionIds.removeAll { $0 == Self.hiddenId(habit) }
        if isHidden { hiddenSectionIds.append(Self.hiddenId(habit)) }
    }
}
