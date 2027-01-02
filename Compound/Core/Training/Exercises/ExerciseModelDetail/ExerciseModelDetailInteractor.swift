//
//  ExerciseModelDetailInteractor.swift
//  Compound
//
//  Created by Andrew Coyle on 28/11/2025.
//

@MainActor
protocol ExerciseModelDetailInteractor: GlobalInteractor, LightDayReading {
    var currentUser: UserModel? { get }
    var allEquipmentTypes: [AnyEquipment] { get }
    var workoutSessions: [WorkoutSessionModel] { get }
    var allWorkoutTemplates: [WorkoutTemplateModel] { get }
    var activeMesocycleRun: MesocycleSchedule.Run? { get }
    func plannedSession(for template: WorkoutTemplateModel, in mesocycleId: String?, microcycleIndex: Int?) async throws -> WorkoutSessionModel
    func deloadRounding(for exercise: WorkoutExerciseModel) -> (Double) -> Double
    func getPreference(templateId: String) -> ExerciseUnitPreference
    var userExercises: [ExerciseModel] { get }
    var systemExercises: [ExerciseModel] { get }
    func updateOwnExercises(_ exercises: [ExerciseModel]) async throws
    func deleteExerciseModel(exerciseId: String) async throws
}

extension CoreInteractor: ExerciseModelDetailInteractor { }
