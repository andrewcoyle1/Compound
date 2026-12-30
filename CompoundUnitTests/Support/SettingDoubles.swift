//
//  SettingDoubles.swift
//  CompoundUnitTests
//

import Foundation
import UserNotifications
@testable import Compound

/// Keeps what is saved, as the managers do, and can refuse it.
@MainActor
class SpySettingInteractor: SpyGlobalInteractor, SettingChangerInteractor {
    struct Refused: Error { }

    var currentUser: UserModel? = UserModel(userId: "user-1")
    var workoutSettings = WorkoutSettings(authorId: "user-1")
    var foodLogSettings = FoodLogSettings(authorId: "user-1")
    var nutritionStrategySettings = NutritionStrategySettings(authorId: "user-1")
    var privateUserSettings = PrivateUserSettings()
    var isAuthorised: UNAuthorizationStatus = .authorized
    var refuses = false
    private(set) var saves: [String] = []

    private func save(_ name: String) throws {
        if refuses { throw Refused() }
        saves.append(name)
    }

    func saveWorkoutSettings(_ settings: WorkoutSettings) async throws {
        try save("workout")
        workoutSettings = settings
    }

    func saveFoodLogSettings(_ settings: FoodLogSettings) async throws {
        try save("food")
        foodLogSettings = settings
    }

    func saveNutritionStrategySettings(_ settings: NutritionStrategySettings) async throws {
        try save("week")
        nutritionStrategySettings = settings
    }

    func updateUnitPreferences(length: LengthUnitPreference, weight: WeightUnitPreference, distance: DistanceUnitPreference) async throws {
        try save("units")
        currentUser = UserModel(
            userId: "user-1", submittedLengthUnitPreference: length, submittedWeightUnitPreference: weight, submittedDistanceUnitPreference: distance
        )
    }

    func updatePrivateUserSettings(_ change: (inout PrivateUserSettings) -> Void) async throws {
        try save("alerts")
        change(&privateUserSettings)
    }

    func setComeBackReminders(isEnabled: Bool) async throws {
        try save("daysAway")
        privateUserSettings.pushComeBackReminders = isEnabled
    }

    func setMealReminders(isEnabled: Bool) async throws {
        try save("meals")
        privateUserSettings.pushMealReminders = isEnabled
    }

    func requestPushAuthorisation() async throws -> Bool {
        saves.append("asked")
        isAuthorised = .authorized
        return true
    }

    func coachSetIsOn(_ isOn: Bool) async throws {
        try save("coach")
        privateUserSettings.coachEnabled = isOn
    }

    func coachWithdrawConsent() async throws {
        try save("consent")
        privateUserSettings.coachConsent = false
    }
}
