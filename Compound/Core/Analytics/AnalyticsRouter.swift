//
//  AnalyticsRouter.swift
//  Compound
//
//  Created by Andrew Coyle on 27/11/2025.
//

import SwiftUI

@MainActor
protocol AnalyticsRouter: GlobalRouter, AskCoachRouter {
    func showProfileViewZoom(transitionId: String?, namespace: Namespace.ID)
    func showProgressMetricView(delegate: ProgressMetricDelegate)
    func showProgressLibraryView()
    func showLogWeightView()
    func showBodyMetricsView(delegate: BodyMetricsDelegate)
    func showProgressPhotosView()
    func showWeightGoalFlow(editing: WeightGoal?)
    func showStrategySettingsView(delegate: StrategySettingsDelegate)
    func showIntegrationsView(delegate: IntegrationsDelegate)
    func showWorkoutTrackerView()
    func showAddMealView(delegate: AddMealDelegate)
    func showYourWeeksView()
}

extension CoreRouter: AnalyticsRouter { }
