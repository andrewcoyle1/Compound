import SwiftUI

@MainActor
protocol MuscleGroupsInteractor: GlobalInteractor {
    var workoutSessions: [WorkoutSessionModel] { get }
    var allExercises: [ExerciseModel] { get }
    var currentUser: UserModel? { get }
    var activeMesocycle: Mesocycle? { get }
    var favouriteGymProfile: GymProfileModel? { get }
}

extension CoreInteractor: MuscleGroupsInteractor { }
