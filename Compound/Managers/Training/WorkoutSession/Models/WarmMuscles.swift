//
//  WarmMuscles.swift
//  Compound
//
//  Which exercises have already warmed up another's muscles, and how many of its warm-ups are left then.
//  The reference is `maths/src/warmUps.ts`, held to `contracts/fixtures/warm-ups-parity.json`. Compound's
//  own rule: no study found tests it (`MethodInfo.warmupSets`).
//

import Foundation

enum WarmMuscles {

    /// An exercise earlier in the workout, as far as it warms others up.
    struct Earlier {
        let name: String
        /// Those it trains directly, not those that only help.
        let mainMuscles: Set<Muscles>
        /// A working set done, or still to come before the exercise asked about.
        let hasWorkingSet: Bool
    }

    /// The exercises that have warmed every one of `mainMuscles`, in workout order, or none while a muscle
    /// is still cold. A muscle that only helped is not warm.
    static func warmedBy(_ mainMuscles: Set<Muscles>, earlier: [Earlier]) -> [String] {
        let warming = earlier.filter { $0.hasWorkingSet && !$0.mainMuscles.isDisjoint(with: mainMuscles) }
        let warm = warming.reduce(into: Set<Muscles>()) { $0.formUnion($1.mainMuscles) }
        guard !mainMuscles.isEmpty, mainMuscles.isSubset(of: warm) else { return [] }
        var seen: Set<String> = []
        return warming.map(\.name).filter { seen.insert($0).inserted }
    }

    /// How many of `count` warm-ups stay once the muscles are warm: none for isolation and core, two for six
    /// reps or fewer, otherwise one.
    static func count(of count: Int, workingReps: Int?, type: ExerciseType?) -> Int {
        switch type {
        case .isolationUpper, .isolationLower, .core:
            return 0
        case .compoundUpper, .compoundLower, nil:
            let isHeavy = workingReps.map { (1...6).contains($0) } ?? false
            return min(count, isHeavy ? 2 : 1)
        }
    }

    /// The last ones of a ramp, which are its heaviest.
    static func keepingHeaviest(of ramp: [WorkoutSetModel], workingReps: Int?, type: ExerciseType?) -> [WorkoutSetModel] {
        ramp.suffix(count(of: ramp.count, workingReps: workingReps, type: type)).enumerated().map { offset, set in
            var set = set
            set.index = offset + 1
            return set
        }
    }
}
