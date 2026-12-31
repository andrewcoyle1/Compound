//
//  WorkoutBest.swift
//  Compound
//
//  What a fix does to the author's best set of an exercise.
//

import Foundation

/// How the best set of an exercise reads once a fix is saved, against how it reads now.
enum WorkoutBestChange: Equatable {
    /// "Best yet: 80 kg × 8"
    case stays(String)
    /// The fix makes one: "New best: 82.5 kg × 8"
    case rises(String)
    /// It was in this workout, and isn't any more: "Your best goes back to 80 kg × 7"
    case falls(String)

    var text: String {
        switch self {
        case .stays(let best): String(localized: "Best yet: \(best)")
        case .rises(let best): String(localized: "New best: \(best)")
        case .falls(let best): String(localized: "Your best goes back to \(best)")
        }
    }

    /// `nil` with nothing done to be a best.
    static func make(
        of exercise: WorkoutExerciseModel,
        before: WorkoutSessionModel,
        after: WorkoutSessionModel,
        history: [WorkoutSessionModel],
        unit: ExerciseWeightUnit
    ) -> WorkoutBestChange? {
        let others = history.filter { $0.id != before.id && $0.authorId == before.authorId && $0.isFinishedWorkout }
        let best = { (sessions: [WorkoutSessionModel]) in
            WorkoutSessionHighlights.best(exercise.templateId, mode: exercise.trackingMode, in: sessions)
        }
        guard let new = best(others + [after]) else { return nil }
        let text = WorkoutSessionHighlights.describe((new.value, new.reps), mode: exercise.trackingMode, unit: unit)
        guard let old = best(others + [before]), (new.value, new.reps) != (old.value, old.reps) else { return .stays(text) }
        return (new.value, new.reps) > (old.value, old.reps) ? .rises(text) : .falls(text)
    }

    /// Far past anything lifted before, so more likely a slip than a record: twice the best or more.
    static func looksLikeASlip(
        _ set: WorkoutSetModel,
        of exercise: WorkoutExerciseModel,
        in session: WorkoutSessionModel,
        history: [WorkoutSessionModel]
    ) -> Bool {
        guard exercise.trackingMode == .weightReps, let load = set.weightKg, load > 0 else { return false }
        let others = history.filter { $0.id != session.id && $0.authorId == session.authorId && $0.isFinishedWorkout }
        guard let best = WorkoutSessionHighlights.best(exercise.templateId, mode: .weightReps, in: others), best.value > 0 else { return false }
        return load >= best.value * 2
    }
}
