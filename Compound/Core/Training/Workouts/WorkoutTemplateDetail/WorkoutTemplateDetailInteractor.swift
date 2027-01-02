//
//  WorkoutTemplateDetailInteractor.swift
//  Compound
//
//  Created by Andrew Coyle on 27/11/2025.
//

@MainActor
protocol WorkoutTemplateDetailInteractor: GlobalInteractor, WorkoutStartInteractor {
    var currentUser: UserModel? { get }
    var mesocycles: [Mesocycle] { get }
    var allWorkoutTemplates: [WorkoutTemplateModel] { get }
    var allExercises: [ExerciseModel] { get }
    var workoutSessions: [WorkoutSessionModel] { get }
    func plannedSession(for template: WorkoutTemplateModel, in mesocycleId: String?, microcycleIndex: Int?) async throws -> WorkoutSessionModel
    func saveWorkoutTemplate(workoutTemplate: WorkoutTemplateModel, image: PlatformImage?) async throws
    func deleteActiveSession() throws
    func deleteWorkoutTemplate(id: String) async throws
    var gymProfiles: [GymProfileModel] { get }
    func trainingGym(for template: WorkoutTemplateModel) -> GymProfileModel?
    var standIns: [StandIn] { get }
    func dropStandIns(_ ids: [String])
    func setTodaysGym(_ gymId: String?)
    func askForLighter(_ ask: LighterAsk?)
    func standingIn(_ template: WorkoutTemplateModel, in mesocycleId: String?, microcycleIndex: Int?) -> WorkoutTemplateModel
    func getPreference(templateId: String) -> ExerciseUnitPreference
}

extension CoreInteractor: WorkoutTemplateDetailInteractor { }

/// Starting a workout from a template. Every Start button goes through
/// `startWorkout(for:in:microcycleIndex:isDeloadCycle:)`, so none of them can skip a deload
/// microcycle's cut or start a mesocycle's day on the wrong week's targets.
@MainActor
protocol WorkoutStartInteractor: LightDayReading {
    var activeSession: WorkoutSessionModel? { get }
    /// `microcycleIndex` is 1-based; nil for a template started on its own.
    func startWorkout(for template: WorkoutTemplateModel, in mesocycleId: String?, microcycleIndex: Int?) async throws
    func updateActiveSession(_ session: WorkoutSessionModel) throws
    /// What a deload's lighter weights round to for `exercise`: its equipment in the user's gym,
    /// as the weight keyboard steps it.
    func deloadRounding(for exercise: WorkoutExerciseModel) -> (Double) -> Double
}

extension WorkoutStartInteractor {
    /// No rounding, for a conformer that knows no gym; `CoreInteractor` rounds to the equipment.
    func deloadRounding(for exercise: WorkoutExerciseModel) -> (Double) -> Double {
        { $0 }
    }

    func startWorkout(
        for template: WorkoutTemplateModel,
        in mesocycleId: String?,
        microcycleIndex: Int?,
        isDeloadCycle: Bool
    ) async throws {
        try await startWorkout(for: template, in: mesocycleId, microcycleIndex: microcycleIndex)
        guard isDeloadCycle, var session = activeSession else { return }
        session.applyDeload { deloadRounding(for: $0) }
        // The workout has started either way; a failed cut leaves the planned weights, not no workout.
        try? updateActiveSession(session)
    }

    /// Ten minutes of the workout that just started. A failed cut leaves the whole workout, not none.
    func keepActiveSessionShort() {
        guard var session = activeSession else { return }
        session.keepShortSets()
        try? updateActiveSession(session)
    }
}
