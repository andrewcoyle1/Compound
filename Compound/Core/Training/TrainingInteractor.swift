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
    /// The last plan put away part-way, and a block that lost a workout after the plan moved on.
    var pausedPlan: PausedPlan? { get }
    var undoneBlock: UndoneBlock? { get }
    func carryOn(_ paused: PausedPlan) async throws
    var activeSession: WorkoutSessionModel? { get }
    var workoutSessions: [WorkoutSessionModel] { get }
    var allExercises: [ExerciseModel] { get }
    var allWorkoutTemplates: [WorkoutTemplateModel] { get }

    func startWorkout(for template: WorkoutTemplateModel, in mesocycleId: String?) async throws
    func startBlankWorkout() async throws

    func deleteActiveSession() throws
}

extension CoreInteractor: TrainingInteractor { }
