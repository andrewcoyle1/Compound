//
//  WorkoutTrackerPresenter+Card.swift
//  Compound
//
//  What is shown beside an exercise's figures: its units, the bodyweight badge and smart
//  progression's note.
//

import SwiftUI

extension WorkoutTrackerPresenter {

    /// The exercise's units, its weight unit as this session enters it (`WorkoutExerciseModel.weightUnit`).
    func units(for exercise: WorkoutExerciseModel) -> ExerciseUnitPreference {
        exercise.units(interactor.getPreference(templateId: exercise.templateId))
    }

    /// The bodyweight `exercise` lifts, for its badge and "BW" labels: `nil` with the setting off or
    /// for a movement that lifts none.
    func bodyweightContribution(for exercise: WorkoutExerciseModel) -> BodyweightContribution? {
        guard showBodyweightContribution else { return nil }
        // ponytail: today's bodyweight, not the session's, so a workout reopened later reads at
        // whatever the scale says then; snapshot it onto the session if history must stay fixed.
        // Read from the library once per exercise rather than on every keystroke.
        if bodyweightPercents[exercise.templateId] == nil {
            let library = interactor.allExercises
            for templateId in Set(workoutSession.exercises.map(\.templateId) + [exercise.templateId]) {
                bodyweightPercents[templateId] = library.first { $0.id == templateId }?.bodyWeightContribution ?? 0
            }
        }
        guard let percent = bodyweightPercents[exercise.templateId], percent > 0 else { return nil }
        return BodyweightContribution(percent: percent, bodyweightKg: interactor.currentWeightKilograms, unit: units(for: exercise).weightUnit)
    }

    func progressionReason(for exercise: WorkoutExerciseModel) -> String? {
        ActiveWorkout.progressionReason(
            suggestion: progressionSuggestion(for: exercise),
            planned: exercise,
            last: previousExercise(for: exercise),
            unit: units(for: exercise).weightUnit
        )
    }

    /// Smart progression's reason for the open exercise, under its figures from when
    /// it is started, until it is acknowledged or the first working set is logged: by
    /// then the user has acted on it. Acknowledged by template, as the suggestion it speaks
    /// for is kept. Sets logged from the Lock Screen while the screen was away take the slot
    /// first, until the next action (see `logReceipt`). With the set plan on, an exercise that
    /// opens with drops, mini-sets or an AMRAP target says what they are after the reason
    /// (`ActiveWorkout.planSummary`), acknowledged with it.
    var progressionNote: String? {
        if let logReceipt { return logReceipt }
        guard let exercise = currentExercise,
              !acknowledgedProgressionNotes.contains(exercise.templateId),
              exercise.loggedSetCount == 0 else { return nil }
        let plan = interactor.workoutSettings.plansSets
            ? ActiveWorkout.planSummary(for: exercise, unit: units(for: exercise).weightUnit)
            : nil
        let note = [progressionReason(for: exercise), plan].compactMap { $0 }
        return note.isEmpty ? nil : note.joined(separator: " ")
    }

    func onProgressionNoteAcknowledged() {
        // The receipt sits in the same slot; dismissing it leaves the progression note to show.
        if logReceipt != nil { return markSetsSeen() }
        guard let exercise = currentExercise else { return }
        acknowledgedProgressionNotes.insert(exercise.templateId)
        interactor.trackEvent(event: Event.progressionNoteAcknowledged)
    }
}
