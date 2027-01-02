//
//  ExercisesInteractor.swift
//  Compound
//
//  Created by Andrew Coyle on 28/11/2025.
//

@MainActor
protocol ExercisesInteractor: GlobalInteractor {
    var currentUser: UserModel? { get }
    var userExercises: [ExerciseModel] { get }
    var workoutSessions: [WorkoutSessionModel] { get }
    func getPreference(templateId: String) -> ExerciseUnitPreference
}

extension CoreInteractor: ExercisesInteractor { }
