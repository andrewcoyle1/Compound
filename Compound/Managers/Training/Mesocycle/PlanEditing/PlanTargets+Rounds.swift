//
//  PlanTargets+Rounds.swift
//  Compound
//
//  How many sets an exercise has in each round of a plan. Written with the same overrides as any other
//  change by round, so every app reads them.
//

import Foundation

extension PlanTargets {

    /// The exercise with `count` sets in each round, given the 1-based round and the sets it has now.
    /// A round whose count stays keeps its targets as they are.
    static func settingCounts(
        on exercise: WorkoutTemplateExercise,
        rounds: Int,
        _ count: (_ round: Int, _ now: Int) -> Int
    ) -> WorkoutTemplateExercise {
        let rounds = max(rounds, 1)
        let lists = (1...rounds).map { round in
            let targets = exercise.setTargets(forMicrocycle: round)
            let sets = count(round, targets.count)
            return sets == targets.count ? targets : withNewIds(withSets(sets, targets))
        }
        var result = exercise
        result.setTargets = lists[0]
        result.setTargetsByMicrocycle = lists.enumerated().dropFirst().map { index, targets in
            MicrocycleSetTargets(fromMicrocycle: index + 1, setTargets: targets)
        } + exercise.setTargetsByMicrocycle.filter { $0.fromMicrocycle > rounds }
        return tidied(result)
    }

    /// One more set every other round from `first` on: 3, 3, 4, 4, 5. Compound's own choice of how fast.
    /// `last` is the last round trained in full, so that an easy one after it goes by the same sets.
    static func addingAsYouGo(from first: Int, last: Int, round: Int, base: Int) -> Int {
        base + max(0, min(round, last) - first) / 2
    }
}
