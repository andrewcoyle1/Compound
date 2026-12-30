//
//  PlanMinutes.swift
//  Compound
//

import Foundation

/// About how long a workout takes (`MethodInfo.workoutLength`): the median of its last five times,
/// else its sets at two and a half minutes each. A change to its sets moves either by the same two and
/// a half minutes a set, so the sets and minutes beside each other always agree. A change to its rests
/// moves it by the rests, and two sets done as a superset share one rest.
@MainActor
enum PlanMinutes {

    static let perSet = TodaysWorkoutCardPresenter.minutesPerWorkingSet

    /// What a pair of sets saves by being done together: the second is done in the first one's rest.
    /// Compound's own choice.
    static let savedByPairing = 1.5

    /// `edited` as it will be trained, where `saved` is how it has been; nil for a workout that is new.
    static func seconds(of edited: WorkoutTemplateModel, saved: WorkoutTemplateModel?, history: [WorkoutSessionModel]) -> TimeInterval {
        guard edited.plannedSets > 0 else { return 0 }
        guard let saved else { return max(Double(edited.plannedSets) * perSet * 60 - pairing(edited), perSet * 60) }
        let before = TodaysWorkoutCardPresenter.estimatedDuration(of: saved, history: history)
        let more = Double(edited.plannedSets - saved.plannedSets) * perSet * 60
        return max(before + more - pairing(edited) + pairing(saved) + restChange(from: saved, to: edited), perSet * 60)
    }

    /// Seconds the workout's supersets save: the sets of all but the longest exercise of each.
    static func pairing(_ workout: WorkoutTemplateModel) -> TimeInterval {
        let groups = Dictionary(grouping: workout.exercises.filter { $0.supersetGroupId != nil }, by: \.supersetGroupId)
        return groups.values.reduce(0) { total, exercises in
            let sets = exercises.map(\.setTargets.count)
            return total + Double(sets.reduce(0, +) - (sets.max() ?? 0)) * savedByPairing * 60
        }
    }

    /// The rest after one of its sets: the plan's own, or what its type gets.
    static func rest(_ slot: WorkoutTemplateExercise) -> Int {
        if let seconds = slot.restSeconds, seconds > 0 { return seconds }
        return slot.exercise.type.map { RestDurationRules.defaultSeconds(for: $0, reps: slot.setTargets.first?.maxReps) } ?? 120
    }

    private static func restChange(from saved: WorkoutTemplateModel, to edited: WorkoutTemplateModel) -> TimeInterval {
        edited.exercises.reduce(0) { total, slot in
            guard let before = saved.exercises.first(where: { $0.id == slot.id }), before.restSeconds != slot.restSeconds else { return total }
            return total + Double((rest(slot) - rest(before)) * slot.setTargets.count)
        }
    }

    /// "~40 min"
    static func text(of edited: WorkoutTemplateModel, saved: WorkoutTemplateModel?, history: [WorkoutSessionModel]) -> String {
        TodaysWorkoutCardPresenter.aboutText(seconds(of: edited, saved: saved, history: history))
    }
}
