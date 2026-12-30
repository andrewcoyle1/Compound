import SwiftUI

@MainActor
protocol HabitsInteractor: GlobalInteractor {
    var workoutSessions: [WorkoutSessionModel] { get }
    var bodyMeasurements: [BodyMeasurementEntry] { get }
    var userMeals: [MealLogModel] { get }
    var weeklyStreak: WeeklyStreak { get }
}

extension CoreInteractor: HabitsInteractor { }
