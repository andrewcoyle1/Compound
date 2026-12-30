import SwiftUI

@MainActor
protocol MuscleGroupsInteractor: GlobalInteractor {
    var workoutSessions: [WorkoutSessionModel] { get }
    var allExercises: [ExerciseModel] { get }
    var currentUser: UserModel? { get }
}

extension CoreInteractor: MuscleGroupsInteractor { }
