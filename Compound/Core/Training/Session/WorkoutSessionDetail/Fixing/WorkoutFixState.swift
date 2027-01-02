//
//  WorkoutFixState.swift
//  Compound
//
//  What is open over a finished workout while a number in it is put right.
//

import Foundation

enum WorkoutFixSheet: String, Identifiable {
    /// One set over its rulers.
    case set
    /// A set that was forgotten.
    case forgotten
    /// Another exercise for the same sets.
    case exercise
    /// The day, the start and how long it took.
    case time
    /// The clock ran on after the last set.
    case leftRunning
    /// Weights that look like pounds.
    case pounds
    case note
    /// Friends, or only its author.
    case whoSees
    case delete
    /// The last set is being taken out.
    case nothingLeft

    var id: String { rawValue }
}

struct WorkoutFixState {

    /// A set on its way in: its figures change here, and in the workout only once it is saved.
    struct Draft: Equatable {
        let exerciseId: String
        var set: WorkoutSetModel
        var isNew = false
    }

    struct Typing: Equatable {
        let metric: StageMetric
        var entry: KeypadEntry
    }

    /// The last fix saved, until the screen closes or the next one.
    struct Done: Equatable {
        /// The whole workout as it was, to put it back.
        let before: WorkoutSessionModel
        var setId: String?
    }

    var sheet: WorkoutFixSheet?
    var draft: Draft?
    var typing: Typing?
    /// Save was pressed on a weight far past anything lifted before; it asks once.
    var isAskingAboutSlip = false
    /// What saving the draft does to the weight suggested next time.
    var next: NextWeightChange?
    /// The exercise whose note is open, or whose sets are moving; `nil` is the workout's own note.
    var exerciseId: String?
    /// What the exercise picker chooses takes the place of `exerciseId` rather than joining the workout.
    var isPickingExercise = false
    /// Runs once the sheet is away, so that one never opens over another.
    var afterSheet: (@MainActor () -> Void)?
    var done: Done?
}
