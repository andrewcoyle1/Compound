//
//  NutritionTargetChartRouter.swift
//  Compound
//
//  Created by Andrew Coyle on 22/09/2026.
//

/// The one destination the weekly target grid needs: Your Plan, where a first plan is made.
@MainActor
protocol NutritionTargetChartRouter: YourPlanEntryRouter { }

extension CoreRouter: NutritionTargetChartRouter { }
