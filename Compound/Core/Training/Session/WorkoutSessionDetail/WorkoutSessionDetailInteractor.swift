//
//  WorkoutSessionDetailInteractor.swift
//  Compound
//
//  Created by Andrew Coyle on 28/11/2025.
//

@MainActor
protocol WorkoutSessionDetailInteractor: GlobalInteractor, TrainingBreaking {
    var currentUser: UserModel? { get }
    var allExercises: [ExerciseModel] { get }
    /// With `showBodyweightContribution`, the volume counts the bodyweight a movement lifts.
    var workoutSettings: WorkoutSettings { get }
    var currentWeightKilograms: Double? { get }
    /// The gyms, for the weights a set's ruler offers.
    var gymProfiles: [GymProfileModel] { get }
    var workoutGymProfile: GymProfileModel? { get }
    /// Who they are becoming, for when the week is done.
    var trainingHabit: TrainingHabit? { get }
    /// Doing it again.
    var allWorkoutTemplates: [WorkoutTemplateModel] { get }
    var activeSession: WorkoutSessionModel? { get }
    func deleteActiveSession() throws
    func startWorkout(for template: WorkoutTemplateModel, in mesocycleId: String?) async throws
    func getUser(userId: String) async throws -> UserModel
    func saveWorkoutSession(_ session: WorkoutSessionModel) async throws
    func getPreference(templateId: String) -> ExerciseUnitPreference
    func setPreference(weightUnit: ExerciseWeightUnit?, distanceUnit: ExerciseDistanceUnit?, for templateId: String)
    func deleteWorkoutSession(id: String) async throws
    /// Whether a workout can be kept from friends yet.
    var canKeepWorkoutsPrivate: Bool { get }
    func setKeptPrivate(_ isKept: Bool, _ session: WorkoutSessionModel) async throws
    func workoutSessions(authoredBy authorId: String) -> [WorkoutSessionModel]
    var stravaIsConnected: Bool { get }
    /// The summary's Strava offer: whether the finished workout has saved, and the sign-in it runs.
    var workoutSessions: [WorkoutSessionModel] { get }
    /// The block this workout was the last of.
    var endedBlock: EndedBlock? { get }
    func stravaAuthenticate() async throws
    func stravaQueueBackfill() -> Int
    func stravaSyncPendingUploads() async
    func stravaUpdateActivity(_ activityId: Int, from session: WorkoutSessionModel) async throws
    /// The first set's weight next time `exercise` is done in this workout, were `session` saved as it is here.
    func nextWeightKg(of exercise: WorkoutExerciseModel, with session: WorkoutSessionModel) async -> Double?
}

extension CoreInteractor: WorkoutSessionDetailInteractor {
    func stravaUpdateActivity(_ activityId: Int, from session: WorkoutSessionModel) async throws {
        try await stravaManager.updateActivity(activityId, from: session)
    }
}
