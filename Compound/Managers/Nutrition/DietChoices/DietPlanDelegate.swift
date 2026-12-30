//
//  DietPlanDelegate.swift
//  Compound
//

import Foundation

struct DietPlanDelegate {
    let preferredDiet: PreferredDiet
    let calorieFloor: CalorieFloor
    let calorieDistribution: CalorieDistribution
    let proteinIntake: ProteinIntake
    var isFromSettings: Bool
    /// The weekdays picked for more calories, Monday = 0. Nil spreads them evenly.
    var highDays: [Int]?

    init(
        preferredDiet: PreferredDiet,
        calorieFloor: CalorieFloor,
        calorieDistribution: CalorieDistribution,
        proteinIntake: ProteinIntake,
        isFromSettings: Bool,
        highDays: [Int]? = nil
    ) {
        self.preferredDiet = preferredDiet
        self.calorieFloor = calorieFloor
        self.calorieDistribution = calorieDistribution
        self.proteinIntake = proteinIntake
        self.isFromSettings = isFromSettings
        self.highDays = highDays
    }

    static var mock: Self {
        Self(preferredDiet: .balanced, calorieFloor: .standard, calorieDistribution: .even, proteinIntake: .moderate, isFromSettings: false)
    }
}
