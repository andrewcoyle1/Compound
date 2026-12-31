//
//  CreateWorkoutRouter.swift
//  Compound
//

@MainActor
protocol CreateWorkoutRouter: GlobalRouter {
    func showExercisesPickerView(delegate: ExercisesPickerDelegate)
    func showSetTargetView(delegate: SetTargetDelegate)
    func showCreateGymProfileView(delegate: CreateGymProfileDelegate)
    func dismissScreen()
}

extension CoreRouter: CreateWorkoutRouter { }
