//
//  WorkoutSetModel+Level.swift
//  Compound
//
//  A machine marked 1 to 12 and with no weights on it. The level is kept as it is: no kilos are made up.
//

import Foundation

extension WorkoutSetModel {

    /// "Level 7"; `nil` for a set with a weight.
    var levelText: String? { level.map { String(localized: "Level \($0)") } }

    /// A drop is one level down each time. Compound's own choice, as a level says nothing of how heavy it is.
    static func dropLevel(from level: Int?, by drops: Int = 1) -> Int? {
        level.map { max(1, $0 - drops) }
    }

    /// Half the level of the first set. Compound's own choice.
    static func warmupLevel(before level: Int?) -> Int? {
        level.map { max(1, $0 / 2) }
    }
}

extension ActiveWorkout {

    /// Whether `first` is the lighter: by weight, or by level where there is none, then by reps.
    static func isLighter(_ first: WorkoutSetModel, _ second: WorkoutSetModel) -> Bool {
        let load = { (set: WorkoutSetModel) in set.weightKg ?? Double(set.level ?? 0) }
        return (load(first), first.reps ?? 0) < (load(second), second.reps ?? 0)
    }
}
