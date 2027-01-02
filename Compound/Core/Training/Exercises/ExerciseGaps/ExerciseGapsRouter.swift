//
//  ExerciseGapsRouter.swift
//  Compound
//

@MainActor
protocol ExerciseGapsRouter: GlobalRouter {
    func showEditExerciseView(delegate: EditExerciseDelegate)
}

extension CoreRouter: ExerciseGapsRouter { }
