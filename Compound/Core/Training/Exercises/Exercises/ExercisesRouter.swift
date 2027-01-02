//
//  ExercisesRouter.swift
//  Compound
//
//  Created by Andrew Coyle on 28/11/2025.
//

@MainActor
protocol ExercisesRouter: GlobalRouter {
    func showCreateExerciseView()
    func showExerciseModelDetailView(delegate: ExerciseModelDetailDelegate)
    func showExerciseGapsView()
}

extension CoreRouter: ExercisesRouter { }
