import SwiftUI

@MainActor
protocol CreateMesocycleInteractor: GlobalInteractor {
    var userId: String? { get }
    var currentUser: UserModel? { get }
    var mesocycles: [Mesocycle] { get }
    var prebuiltMesocycles: [Mesocycle] { get }
    var workoutSessions: [WorkoutSessionModel] { get }
    var allExercises: [ExerciseModel] { get }
    var userWorkoutTemplates: [WorkoutTemplateModel] { get }
}

extension CoreInteractor: CreateMesocycleInteractor { }
