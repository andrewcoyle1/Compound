//
//  TrainingRouter.swift
//  Compound
//
//  Created by Andrew Coyle on 27/11/2025.
//

import SwiftUI

@MainActor
protocol TrainingRouter: BlockEndEntryRouter, RacePlanEntryRouter {
#if DEV || MOCK
func showDevSettingsView()
#endif
    func showMesocycleLibraryView()
    func showPlanStopView(delegate: PlanStopDelegate)
    func showUndoneBlockView()
    func showWorkoutsView(delegate: WorkoutsDelegate)
    func showWorkoutHistoryView()
    func showExercisesView()
    func showWorkoutTemplateDetailView(delegate: WorkoutTemplateDetailDelegate)
    func showWorkoutSessionDetailView(delegate: WorkoutSessionDetailDelegate)
    func showWorkoutTrackerView()
    func showProfileViewZoom(transitionId: String?, namespace: Namespace.ID)
}

extension CoreRouter: TrainingRouter { }
