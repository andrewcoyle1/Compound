//
//  TrainingInteractor.swift
//  Compound
//
//  Created by Andrew Coyle on 27/11/2025.
//

@MainActor
protocol TrainingInteractor: GlobalInteractor {
    var currentUser: UserModel? { get }
    var userImageUrl: String? { get }
    var activeMesocycle: Mesocycle? { get }
    /// A block that is done and waits for what comes next.
    var endedBlock: EndedBlock? { get }
    var mesocycles: [Mesocycle] { get }
    var activeSession: WorkoutSessionModel? { get }
    var workoutSessions: [WorkoutSessionModel] { get }
    var favouriteGymProfile: GymProfileModel? { get }
    var allExercises: [ExerciseModel] { get }
    var allWorkoutTemplates: [WorkoutTemplateModel] { get }
    func getAuthId() throws -> String
    func getWorkoutTemplate(id: String) async throws -> WorkoutTemplateModel
    func updateActiveSession(_ session: WorkoutSessionModel) throws
    func saveWorkoutSession(_ session: WorkoutSessionModel) async throws
    
    func startWorkout(for template: WorkoutTemplateModel, in mesocycleId: String?) async throws
    func startBlankWorkout() async throws

    func deleteActiveSession() throws
    func getPreference(templateId: String) -> ExerciseUnitPreference
}

extension CoreInteractor: TrainingInteractor { }
