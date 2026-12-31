//
//  NutritionRouter.swift
//  Compound
//
//  Created by Andrew Coyle on 27/11/2025.
//

import SwiftUI

@MainActor
protocol NutritionRouter: GlobalRouter, AskCoachRouter, YourPlanEntryRouter {
    func showAddMealView(delegate: AddMealDelegate)
    func showMealDetailView(delegate: MealDetailDelegate)
    func showProfileViewZoom(transitionId: String?, namespace: Namespace.ID)
    func showCalendarViewZoom(
        delegate: CalendarDelegate,
        onDismiss: (() -> Void)?,
        onDidDismiss: (() -> Void)?,
        transitionId: String?,
        namespace: Namespace.ID
    )

    func showTimelineActionsView(delegate: TimelineActionsDelegate)
    func showFoodLogSettingsView(delegate: FoodLogSettingsDelegate)
    func showNutritionOverviewView(delegate: NutritionOverviewDelegate)
    func showFoodsView()
    func showRecipesView()
}

extension CoreRouter: NutritionRouter { }
