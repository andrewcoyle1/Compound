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

    func saveWorkoutSession(_ session: WorkoutSessionModel) async throws
    func deleteWorkoutSession(id: String) async throws
    func syncAllRemoteDataIfLoggedIn() async
}

extension CoreInteractor: WorkoutHistoryInteractor { }
