//
//  ExerciseModelDetailRouter.swift
//  Compound
//
//  Created by Andrew Coyle on 28/11/2025.
//

@MainActor
protocol ExerciseModelDetailRouter: GlobalRouter, AskCoachRouter, PickMusclesRouter {
    func showWorkoutTemplateDetailView(delegate: WorkoutTemplateDetailDelegate)
    func showEditExerciseView(delegate: EditExerciseDelegate)
#if DEV || MOCK
func showDevSettingsView()
#endif
}

extension CoreRouter: ExerciseModelDetailRouter { }
