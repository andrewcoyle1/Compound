//
//  WorkoutHistoryInteractor.swift
//  Compound
//
//  Created by Andrew Coyle on 28/11/2025.
//

@MainActor
protocol WorkoutHistoryInteractor: GlobalInteractor {
    var currentUser: UserModel? { get }
    var workoutSessions: [WorkoutSessionModel] { get }
    /// Runs and rides from Strava. The owner's own screens only, never anywhere followers see.
    var stravaImportedActivities: [StravaImportedActivity] { get }

    func saveWorkoutSession(_ session: WorkoutSessionModel) async throws
    func syncAllRemoteDataIfLoggedIn() async
}

extension CoreInteractor: WorkoutHistoryInteractor { }
