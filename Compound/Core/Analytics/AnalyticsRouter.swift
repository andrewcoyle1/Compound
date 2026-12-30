//
//  AnalyticsRouter.swift
//  Compound
//
//  Created by Andrew Coyle on 27/11/2025.
//

import SwiftUI

@MainActor
protocol AnalyticsRouter: GlobalRouter, AskCoachRouter, YourPlanEntryRouter, GoalReachedEntryRouter {
    func showProfileViewZoom(transitionId: String?, namespace: Namespace.ID)
    func showProgressMetricView(delegate: ProgressMetricDelegate)
    func showProgressLibraryView()
    func showLogWeightView()
    func showMeasureView(delegate: MeasureDelegate)
    func showProgressPhotosView()
    func showStrategySettingsView(delegate: StrategySettingsDelegate)
    func showIntegrationsView(delegate: IntegrationsDelegate)
    func showWorkoutTrackerView()
    func showAddMealView(delegate: AddMealDelegate)
    func showYourWeeksView()
}

extension CoreRouter: AnalyticsRouter { }
