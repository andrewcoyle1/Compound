//
//  TrackerStage.swift
//  Compound
//
//  What the workout screen holds that the workout doesn't: which part of it is showing, a set being
//  fixed, a number being typed.
//

import Foundation

struct TrackerStage: Equatable {

    /// The rulers for the next set, opened while the rest still runs.
    var isAdjusting = false
    /// The next set's tile was tapped: what can be done with the set is over the button.
    var isNextOpen = false
    /// A set other than the next one, changed on a copy until it is saved.
    var fixing: Fix?
    /// All the exercises, in place of the one being done.
    var isListOpen = false
    var sheet: Sheet?
    /// What the warm-up sheet has so far.
    var warmup: WarmupDraft?
    /// What a figure's keypad has so far.
    var typing: Typing?
    /// Timed sets whose time is typed or turned to rather than held against the clock.
    var typedTimeSetIds: Set<String> = []
    /// Sets just deleted, which can be put back until the next one is logged.
    var removed: Removed?
    /// The set logged last here, until the next one is.
    var justLogged: JustLogged?

    struct JustLogged: Equatable {
        let setId: String
        /// With a rest to follow, its card offers Undo. Without one, a row over the button does.
        let restFollows: Bool
        /// When the rest that the log cut short would have ended.
        let interruptedRestEnd: Date?
    }

    struct Fix: Equatable {
        let exerciseId: String
        var draft: WorkoutSetModel
        var isLogged: Bool { draft.completedAt != nil }
    }

    enum Sheet: Identifiable, Equatable {
        /// "+": a set of any kind.
        case add
        /// The warm-ups to choose from.
        case warmUp
        /// "…": the exercise's and the workout's other actions.
        case more
        /// Sets are left: finish now?
        case finish
        /// Nothing logged for an hour since this time.
        case stillTraining(lastSet: Date)
        /// What to do in place of the open exercise.
        case swap
        /// Which exercise a set logged by mistake was.
        case move(setId: String)

        var id: String {
            switch self {
            case .add: "add"
            case .warmUp: "warmUp"
            case .more: "more"
            case .finish: "finish"
            case .stillTraining: "stillTraining"
            case .swap: "swap"
            case .move: "move"
            }
        }
    }

    struct Typing: Equatable {
        let metric: StageMetric
        var entry: KeypadEntry
    }

    struct Removed: Equatable {
        let exerciseId: String
        let sets: [RemovedSet]
    }

    /// Back to the next set, as after a log.
    mutating func settle() {
        isAdjusting = false
        isNextOpen = false
        fixing = nil
        typing = nil
        isListOpen = false
        removed = nil
        justLogged = nil
    }
}

/// A deleted set and where it was.
struct RemovedSet: Equatable {
    let offset: Int
    let set: WorkoutSetModel
}

/// A set with the exercise it belongs to.
struct StageSet: Equatable {
    let exercise: WorkoutExerciseModel
    let set: WorkoutSetModel
}

/// One of a set's figures.
enum StageMetric: Hashable {
    case weight
    /// The number a machine without weights is set to.
    case level
    case reps
    case distance
    case time
}

/// What the workout screen is showing.
enum StageMoment: Equatable {
    /// No exercises, or none with a set.
    case empty
    case list
    case paused
    /// Every set is logged.
    case allDone
    /// A set that isn't the next one, being changed.
    case fixing
    /// A timed set against the clock.
    case holding
    /// The figures of the next set.
    case set
    /// Between two sets: how the last one went, and what comes next.
    case between
}
