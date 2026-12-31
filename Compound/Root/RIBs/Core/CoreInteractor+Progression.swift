//
//  CoreInteractor+Progression.swift
//  Compound
//
//  Smart progression's two entry points: the prefill a session is built with, and the
//  suggestions the tracker screen keeps so it can explain itself and adjust live.
//

import Foundation

/// The equipment and unit one template exercise will start a session on, worked out once so the
/// prefill's suggestions and the session itself agree (`SessionLoadChoice`).
struct SessionLoad {
    let resistanceEquipment: [EquipmentRef]?
    let weightUnit: ExerciseWeightUnit?
}

extension CoreInteractor {

    /// How the working sets of a session started from `template` should be filled in.
    ///
    /// `.smartProgression` runs the engine per exercise; an exercise with no history yields
    /// `.noHistory` and falls back to the previous session's values, which is what the user would
    /// have seen anyway.
    func sessionPrefill(
        for template: WorkoutTemplateModel,
        authorId: String,
        mesocycleId: String?,
        loads: [SessionLoad]
    ) async -> SessionPrefill {
        switch workoutSettings.smartProgressionInitialLogFill {
        case .previousValues:
            return .previousValues
        case .empty:
            return .empty
        case .smartProgression where currentUser?.hasAcceptedHealthNotice == false:
            // Last time's weights are a log; a suggested one is advice, which the health notice comes before.
            return .previousValues
        case .smartProgression:
            let contexts = template.exercises.enumerated().map { index, templateExercise in
                ProgressionPlanner.ExerciseContext(
                    templateExercise: templateExercise,
                    preferredWeightUnit: index < loads.count ? loads[index].weightUnit : nil,
                    resistanceEquipment: index < loads.count ? loads[index].resistanceEquipment : nil,
                    occurrence: template.exercises[..<index].filter { $0.exercise.id == templateExercise.exercise.id }.count
                )
            }
            return .suggestions(
                await suggestions(
                    for: contexts,
                    workoutTemplateId: template.id,
                    authorId: authorId,
                    mesocycleId: mesocycleId,
                    gymProfile: workoutGymProfile
                )
            )
        }
    }

    /// The suggestions for a session already under way, so the tracker can show why a set reads
    /// the way it does and re-suggest the sets still to come. Keyed by `ActiveWorkout.historyKey`.
    func progressionSuggestions(
        for session: WorkoutSessionModel,
        gymProfile: GymProfileModel?
    ) async -> [String: ProgressionSuggestion] {
        guard let user = currentUser, user.hasAcceptedHealthNotice else { return [:] }
        let authorId = user.userId

        let contexts = session.exercises.map { exercise in
            ProgressionPlanner.ExerciseContext(
                sessionExercise: exercise,
                exercise: allExercises.first(where: { $0.id == exercise.templateId }),
                preferredWeightUnit: exercise.weightUnit ?? getPreference(templateId: exercise.templateId).weightUnit,
                occurrence: session.occurrence(of: exercise)
            )
        }

        return await suggestions(
            for: contexts,
            workoutTemplateId: session.workoutTemplateId,
            authorId: authorId,
            mesocycleId: session.mesocycleId,
            gymProfile: gymProfile ?? workoutGymProfile
        )
    }

    /// The first set's weight next time `exercise` is done in its workout, were `session` saved as it is here.
    /// `nil` where the app suggests none.
    func nextWeightKg(of exercise: WorkoutExerciseModel, with session: WorkoutSessionModel) async -> Double? {
        guard workoutSettings.smartProgressionInitialLogFill == .smartProgression,
              let user = currentUser, user.hasAcceptedHealthNotice, user.userId == session.authorId,
              let template = allWorkoutTemplates.first(where: { $0.id == session.workoutTemplateId }),
              let planned = template.exercises.first(where: { $0.exercise.id == exercise.templateId }) else { return nil }
        let context = ProgressionPlanner.ExerciseContext(
            templateExercise: planned,
            preferredWeightUnit: exercise.weightUnit ?? getPreference(templateId: exercise.templateId).weightUnit,
            resistanceEquipment: exercise.activeVariation?.resistanceEquipment,
            occurrence: session.occurrence(of: exercise)
        )
        let suggested = await suggestions(
            for: [context],
            workoutTemplateId: template.id,
            authorId: session.authorId,
            mesocycleId: session.mesocycleId,
            gymProfile: workoutGymProfile,
            replacing: session
        )
        return suggested[context.historyKey]?.sets.first?.weightKg
    }

    /// What a deload's lighter weights round to for `exercise` (`WorkoutStartInteractor`): the
    /// equipment chosen for it in the workout's gym, in the exercise's unit, as the keyboard steps.
    func deloadRounding(for exercise: WorkoutExerciseModel) -> (Double) -> Double {
        let context = ProgressionPlanner.ExerciseContext(
            sessionExercise: exercise,
            exercise: allExercises.first(where: { $0.id == exercise.templateId }),
            preferredWeightUnit: exercise.weightUnit ?? getPreference(templateId: exercise.templateId).weightUnit
        )
        let rule = WeightRoundingRule(
            exercise: context.exercise,
            gymProfile: workoutGymProfile,
            preferredWeightUnit: context.preferredWeightUnit,
            resistanceEquipment: context.resistanceEquipment
        )
        return rule.round
    }

    /// History is resolved per exercise, because `previousWorkoutReference` is: an exercise this
    /// workout has never held falls back to wherever the user last performed it, and that fallback
    /// is decided one exercise at a time. `ProgressionPlanner.suggestions` takes one session list
    /// for a batch of contexts, so each context is asked for on its own and the answers merged.
    private func suggestions(
        for contexts: [ProgressionPlanner.ExerciseContext],
        workoutTemplateId: String?,
        authorId: String,
        mesocycleId: String?,
        gymProfile: GymProfileModel?,
        replacing changed: WorkoutSessionModel? = nil
    ) async -> [String: ProgressionSuggestion] {
        var result: [String: ProgressionSuggestion] = [:]

        for context in contexts {
            let history = await previousSessions(
                forExerciseTemplateId: context.templateId,
                workoutTemplateId: workoutTemplateId,
                authorId: authorId,
                mesocycleId: mesocycleId,
                // Deeper than the three the engine reads: deload weeks and sessions on another
                // kind of load are passed over (`ProgressionPlanner.history`).
                limit: 10
            )
            .map { $0.id == changed?.id ? changed ?? $0 : $0 }
            let suggestion = ProgressionPlanner.suggestions(
                for: [context],
                history: history,
                adjustmentMode: workoutSettings.smartProgressionAdjustmentMode,
                gymProfile: gymProfile,
                amrap: workoutSettings.amrapProgression
            )
            result.merge(suggestion) { _, latest in latest }
        }

        return result
    }
}
