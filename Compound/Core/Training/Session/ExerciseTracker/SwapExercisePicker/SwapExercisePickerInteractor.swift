//
//  SwapExercisePickerInteractor.swift
//  Compound
//

@MainActor
protocol SwapExercisePickerInteractor: GlobalInteractor {
    var allExercises: [ExerciseModel] { get }
    var workoutSessions: [WorkoutSessionModel] { get }
    var activeSession: WorkoutSessionModel? { get }
}

extension CoreInteractor: SwapExercisePickerInteractor {}
