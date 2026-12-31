//
//  CreateWorkoutInteractor.swift
//  Compound
//

import SwiftUI

@MainActor
protocol CreateWorkoutInteractor: GlobalInteractor {
    var currentUser: UserModel? { get }
    var gymProfiles: [GymProfileModel] { get }
    var favouriteGymProfile: GymProfileModel? { get }
    /// How long the workout has taken before.
    var workoutSessions: [WorkoutSessionModel] { get }
    func saveWorkoutTemplate(workoutTemplate: WorkoutTemplateModel, image: PlatformImage?) async throws
}

extension CoreInteractor: CreateWorkoutInteractor { }
