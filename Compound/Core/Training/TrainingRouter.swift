//
//  TrainingRouter.swift
//  Compound
//
//  Created by Andrew Coyle on 27/11/2025.
//

import SwiftUI

@MainActor
protocol TrainingRouter: BlockEndEntryRouter {
#if DEV || MOCK
func showDevSettingsView()
#endif
    func showMesocycleLibraryView()
    func showMacrocyclesView()
    func showFinishedBlocksView()
    func showMacrocycleDetailView(delegate: MacrocycleDetailDelegate)
    func showWorkoutsView(delegate: WorkoutsDelegate)
    func showWorkoutHistoryView()
    func showExercisesView()
    func showExerciseDetailView(templateId: String, name: String, delegate: ExerciseDetailDelegate, themeColor: Color?)
    func showWorkoutTemplateDetailView(delegate: WorkoutTemplateDetailDelegate)
    func showWorkoutSessionDetailView(delegate: WorkoutSessionDetailDelegate)
    func showWorkoutTrackerView()
    func showCreateMesocycleView(delegate: CreateMesocycleDelegate)
    func showCreateWorkoutView(delegate: CreateWorkoutDelegate)
    func showCreateExerciseView()
    func showProfileViewZoom(transitionId: String?, namespace: Namespace.ID)
    func showEditMesocycleView(delegate: EditMesocycleDelegate)
}

extension CoreRouter: TrainingRouter { }
