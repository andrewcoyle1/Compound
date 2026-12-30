//
//  NextTarget.swift
//  Compound
//

import Foundation

/// What to lift next, and how it differs from last time: "60 kg × 11", "1 rep up". The target is the
/// tracker's own; this only puts it in words.
struct NextTarget: Equatable {
    /// "60 kg × 11". Nil with nothing to go on yet.
    let figure: String?
    /// "1 rep up", "2.5 kg up", "same again". Nil the first time.
    let change: String?

    @MainActor
    init(planned: WorkoutExerciseModel, last: WorkoutExerciseModel?, preference: ExerciseUnitPreference) {
        var unit = preference
        // The unit the session will enter it in: the equipment's, unless the user chose.
        unit.weightUnit = planned.weightUnit ?? preference.weightUnit
        let first = planned.workingSets.first
        figure = TodaysWorkoutCardPresenter.targetDetail(first, mode: planned.trackingMode, unit: unit)
        change = figure == nil ? nil : Self.change(
            from: last?.loggedWorkingSets.first, to: first, mode: planned.trackingMode, unit: unit.weightUnit
        )
    }

    private static func change(from last: WorkoutSetModel?, to next: WorkoutSetModel?, mode: TrackingMode, unit: ExerciseWeightUnit) -> String? {
        guard mode == .weightReps || mode == .repsOnly, let last, let next else { return nil }
        if mode == .weightReps, let before = last.loadKg, let after = next.loadKg, abs(after - before) > 0.05 {
            let weight = Format.weight(kg: abs(after - before), unit: unit)
            return after > before ? String(localized: "\(weight) up") : String(localized: "\(weight) lighter")
        }
        if let before = last.level, let after = next.level, before != after {
            return after > before ? String(localized: "\(after - before) levels up") : String(localized: "\(before - after) levels down")
        }
        guard let before = last.reps, let after = next.reps else { return nil }
        if after == before { return String(localized: "same again") }
        return after > before ? String(localized: "\(after - before) reps up") : String(localized: "\(before - after) fewer reps")
    }

    /// The last time each exercise was logged, by its id. `sessions` in any order.
    static func lastTimes(in sessions: [WorkoutSessionModel]) -> [String: WorkoutExerciseModel] {
        var last: [String: WorkoutExerciseModel] = [:]
        for session in sessions.filter(\.isFinishedWorkout).sorted(by: { $0.dateCreated > $1.dateCreated }) {
            for exercise in session.exercises where last[exercise.templateId] == nil && !exercise.loggedWorkingSets.isEmpty {
                last[exercise.templateId] = exercise
            }
        }
        return last
    }
}
