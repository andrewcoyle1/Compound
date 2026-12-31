//
//  ExerciseTrackerDelegate.swift
//  Compound
//
//  What an exercise's actions and its set table are handed, by the live tracker (`WorkoutTrackerView`)
//  and a finished workout's editor (`ExerciseEditorView`) alike.
//

import SwiftUI

struct ExerciseTrackerDelegate {
    let exercise: Binding<WorkoutExerciseModel>
    let lastExercise: WorkoutExerciseModel?
    var allWorkoutExercises: [WorkoutExerciseModel] = []
    /// What the engine suggests for this exercise's working sets, shown by the Auto column.
    var progressionSuggestion: ProgressionSuggestion?
    /// The note this exercise was left with last session, shown as a hint when writing this one.
    var previousNote: String?
    var onSetSupersetGroup: @MainActor (String, String?) -> Void = { _, _ in }
    var onDeleteExercise: @MainActor () -> Void = { }
    /// Moves the exercise a place earlier (-1) or later (1); `nil` where the order isn't changed here.
    var onMove: (@MainActor (Int) -> Void)?
    /// Saves this session's note on the exercise; an empty string clears it.
    var onUpdateNote: @MainActor (String) -> Void = { _ in }
    /// Saves the exercise's mesocycle note; `nil` outside a mesocycle, where there is none to edit.
    var onUpdateMesocycleNote: (@MainActor (String) -> Void)?
    /// The live tracker makes a swap itself, keeping the logged sets on the old exercise. `nil`
    /// swaps in place (`ExerciseTrackerPresenter.onSwapPressed`).
    var onSwap: (@MainActor (ExerciseModel) -> Void)?
}

extension ExerciseTrackerDelegate {

    /// A set's row in the table, and what the plate calculator reads.
    ///
    /// Matched on the side as well as the number: a left set inheriting the right arm's last
    /// weight sends the user chasing the other arm's numbers. A drop is matched on its kind, and
    /// has no suggestion of its own: its parent's would fill it with the heavier figures.
    func rowDelegate(for set: WorkoutSetModel, showAutoRanges: Bool) -> SetTrackerRowDelegate {
        let current = exercise.wrappedValue
        return SetTrackerRowDelegate(
            exercise: exercise,
            set: binding(for: set),
            lastSet: ActiveWorkout.lastSet(for: set, in: current, last: lastExercise),
            progressionSuggestion: set.isSubSet ? nil : progressionSuggestion?.suggestedSet(for: set, in: current),
            showAutoRanges: showAutoRanges
        )
    }

    /// The set by id, not by position: a binding by index reads past the end once an earlier set
    /// is deleted with the keyboard open. Once the set is gone the getter hands back what it last
    /// held, and the setter has nothing to write.
    private func binding(for set: WorkoutSetModel) -> Binding<WorkoutSetModel> {
        let exercise = exercise
        let id = set.id
        return Binding(
            get: { exercise.wrappedValue.sets.first { $0.id == id } ?? set },
            set: { updated in
                guard let index = exercise.wrappedValue.sets.firstIndex(where: { $0.id == id }) else { return }
                exercise.wrappedValue.sets[index] = updated
            }
        )
    }
}

extension WorkoutExerciseModel {

    /// Done warm-ups, which the table folds into one line (`LoggedWarmupsGroup`).
    var loggedWarmups: [WorkoutSetModel] {
        sets.filter { $0.isWarmup && $0.completedAt != nil }
    }

    /// Every set the table draws as a row of its own.
    var unfoldedSets: [WorkoutSetModel] {
        sets.filter { !$0.isWarmup || $0.completedAt == nil }
    }
}
