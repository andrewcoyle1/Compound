//
//  ExerciseGapsInteractor.swift
//  Compound
//

@MainActor
protocol ExerciseGapsInteractor: GlobalInteractor {
    var userExercises: [ExerciseModel] { get }
    var systemExercises: [ExerciseModel] { get }
    func updateOwnExercises(_ exercises: [ExerciseModel]) async throws
}

extension CoreInteractor: ExerciseGapsInteractor { }
