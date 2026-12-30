//
//  NutritionRouter.swift
//  Compound
//
//  Created by Andrew Coyle on 27/11/2025.
//

import SwiftUI

@MainActor
protocol NutritionRouter: GlobalRouter, CalendarHeaderRouter, AskCoachRouter {
    func showAddMealView(delegate: AddMealDelegate)
    func showMealDetailView(delegate: MealDetailDelegate)
    func showProfileViewZoom(transitionId: String?, namespace: Namespace.ID)
    func showPreferredDietView(isFromSettings: Bool)

    func showTimelineActionsView(delegate: TimelineActionsDelegate)
    func showFoodLogSettingsView(delegate: FoodLogSettingsDelegate)
    func showNutritionOverviewView(delegate: NutritionOverviewDelegate)
    func showFoodsView()
    func showRecipesView()
}

extension CoreRouter: NutritionRouter { }
