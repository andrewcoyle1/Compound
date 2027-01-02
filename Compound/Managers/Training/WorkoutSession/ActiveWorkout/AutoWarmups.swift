//
//  AutoWarmups.swift
//  Compound
//

import Foundation

/// The warm-ups the app gave an exercise, to tell them from somebody's own.
struct AutoWarmups: Codable, Equatable {
    /// The exercises that had warmed its muscles; empty while they are cold.
    let warmedBy: [String]
    let sets: [Mark]
    /// How many it has when cold.
    let fullCount: Int

    struct Mark: Codable, Equatable {
        let id: String
        let weightKg: Double?
        let reps: Int?
        let level: Int?

        init(_ set: WorkoutSetModel) {
            id = set.id
            weightKg = set.weightKg
            reps = set.reps
            level = set.level
        }
    }

    /// Nothing of the exercise is logged, and its warm-ups are as the app left them.
    func isUntouched(in exercise: WorkoutExerciseModel) -> Bool {
        exercise.sets.allSatisfy { $0.completedAt == nil } && exercise.warmups.map(Mark.init) == sets
    }
}

extension WorkoutExerciseModel {
    var warmups: [WorkoutSetModel] { sets.filter(\.isWarmup) }
}

extension [WorkoutSetModel] {
    /// Numbered from one in the order they are in.
    var renumbered: [WorkoutSetModel] {
        enumerated().map { offset, set in
            var set = set
            set.index = offset + 1
            return set
        }
    }
}
