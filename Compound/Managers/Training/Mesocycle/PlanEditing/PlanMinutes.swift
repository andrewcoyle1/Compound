//
//  PlanMinutes.swift
//  Compound
//

import Foundation

/// About how long a workout takes (`MethodInfo.workoutLength`): the median of its last five times,
/// else its sets at two and a half minutes each. A change to its sets moves either by the same two and
/// a half minutes a set, so the sets and minutes beside each other always agree.
@MainActor
enum PlanMinutes {

    static let perSet = TodaysWorkoutCardPresenter.minutesPerWorkingSet

    /// `edited` as it will be trained, where `saved` is how it has been; nil for a workout that is new.
    static func seconds(of edited: WorkoutTemplateModel, saved: WorkoutTemplateModel?, history: [WorkoutSessionModel]) -> TimeInterval {
        guard edited.plannedSets > 0 else { return 0 }
        guard let saved else { return Double(edited.plannedSets) * perSet * 60 }
        let before = TodaysWorkoutCardPresenter.estimatedDuration(of: saved, history: history)
        let more = Double(edited.plannedSets - saved.plannedSets) * perSet * 60
        return max(before + more, perSet * 60)
    }

    /// "~40 min"
    static func text(of edited: WorkoutTemplateModel, saved: WorkoutTemplateModel?, history: [WorkoutSessionModel]) -> String {
        TodaysWorkoutCardPresenter.aboutText(seconds(of: edited, saved: saved, history: history))
    }
}
