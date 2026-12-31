//
//  EnergyBalanceInteractor.swift
//  Compound
//
//  Created by Cursor on 07/02/2026.
//

import SwiftUI

@MainActor
protocol EnergyBalanceInteractor: GlobalInteractor {
    var currentUser: UserModel? { get }
    var draftMeal: MealLogModel? { get }
    var foodDays: FoodDays { get }
    var bodyMeasurements: [BodyMeasurementEntry] { get }
    var expenditureHistory: [ExpenditureEstimate] { get }
    var currentExpenditure: ExpenditureEstimate { get }
    var expenditureKcalPerKg: Double { get }
    var currentGoal: WeightGoal? { get }
    var currentDietPlan: DietPlan? { get }
    var analyticsSettings: AnalyticsSettings { get }
}

extension CoreInteractor: EnergyBalanceInteractor { }
