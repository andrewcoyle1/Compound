//
//  PlanTargets.swift
//  Compound
//
//  An exercise's targets round by round, and a change to them from one round on or for that round
//  alone. Both are written with the overrides a template exercise already has
//  (`setTargetsByMicrocycle`), so every app reads them. Pure, so the plan editor's rules are tested here.
//

import Foundation

/// How long a change to an exercise lasts.
enum PlanScope: Hashable, CaseIterable {
    case fromNowOn
    case onlyThisRound
}

enum PlanTargets {

    static let mostSets = 12
    static let mostReps = 50

    // MARK: - From when

    /// `exercise` with `targets` from the 1-based `round` on, or for that round alone.
    ///
    /// "From now on" means what it says: a later round's own targets give way to these. Rounds before
    /// are left as they were. For one round alone, the next goes back to what it would have been.
    static func setting(
        _ targets: [SetTarget],
        on exercise: WorkoutTemplateExercise,
        round: Int,
        scope: PlanScope,
        rounds: Int
    ) -> WorkoutTemplateExercise {
        var result = exercise
        let before = exercise.setTargetsByMicrocycle.filter { $0.fromMicrocycle < round }
        switch scope {
        case .fromNowOn where round <= 1:
            result.setTargets = targets
            result.setTargetsByMicrocycle = []
        case .fromNowOn:
            result.setTargetsByMicrocycle = before + [MicrocycleSetTargets(fromMicrocycle: round, setTargets: targets)]
        case .onlyThisRound:
            var later = exercise.setTargetsByMicrocycle.filter { $0.fromMicrocycle > round }
            if round < rounds, !later.contains(where: { $0.fromMicrocycle == round + 1 }) {
                let after = exercise.setTargets(forMicrocycle: round + 1)
                later.append(MicrocycleSetTargets(fromMicrocycle: round + 1, setTargets: after))
            }
            result.setTargetsByMicrocycle = before + [MicrocycleSetTargets(fromMicrocycle: round, setTargets: targets)] + later
        }
        return tidied(result)
    }

    /// The rounds after `round` that have targets of their own, which "from now on" replaces.
    static func laterRounds(of exercise: WorkoutTemplateExercise, after round: Int, rounds: Int) -> [Int] {
        exercise.setTargetsByMicrocycle.map(\.fromMicrocycle).filter { $0 > round && $0 <= rounds }.sorted()
    }

    /// The overrides in order, without those that repeat what already held.
    static func tidied(_ exercise: WorkoutTemplateExercise) -> WorkoutTemplateExercise {
        var result = exercise
        var holding = exercise.setTargets
        result.setTargetsByMicrocycle = exercise.setTargetsByMicrocycle
            .sorted { $0.fromMicrocycle < $1.fromMicrocycle }
            .filter { override in
                guard !isSame(override.setTargets, holding) else { return false }
                holding = override.setTargets
                return true
            }
        return result
    }

    // MARK: - Same or not

    /// Whether two lists ask for the same sets. A set's own id is not part of what it asks.
    static func isSame(_ first: [SetTarget], _ second: [SetTarget]) -> Bool {
        first.map(withoutId) == second.map(withoutId)
    }

    /// Whether two versions of an exercise ask for the same thing in every round. The plan's own copy of
    /// the exercise can be older than the library's, which changes nothing it asks for.
    static func isSame(_ first: WorkoutTemplateExercise, _ second: WorkoutTemplateExercise) -> Bool {
        guard first.exercise.id == second.exercise.id else { return false }
        var other = comparable(second)
        other.exercise = first.exercise
        return comparable(first) == other
    }

    private static func comparable(_ exercise: WorkoutTemplateExercise) -> WorkoutTemplateExercise {
        var result = tidied(exercise)
        result.setTargets = result.setTargets.map(withoutId)
        result.setTargetsByMicrocycle = result.setTargetsByMicrocycle.map {
            MicrocycleSetTargets(fromMicrocycle: $0.fromMicrocycle, setTargets: $0.setTargets.map(withoutId))
        }
        return result
    }

    private static func withoutId(_ target: SetTarget) -> SetTarget {
        var result = target
        result.id = ""
        return result
    }

    // MARK: - Sets, reps and effort

    /// More sets repeat the last one; fewer lose the last ones.
    static func withSets(_ count: Int, _ targets: [SetTarget]) -> [SetTarget] {
        let count = min(max(count, 1), max(mostSets, targets.count))
        var result = Array(targets.prefix(count))
        while result.count < count {
            var next = result.last ?? .standard(setNumber: 1)
            next.id = UUID().uuidString
            next.setNumber = result.count + 1
            result.append(next)
        }
        return result
    }

    /// The same sets as sets of their own.
    static func withNewIds(_ targets: [SetTarget]) -> [SetTarget] {
        targets.map { target in
            var result = target
            result.id = UUID().uuidString
            return result
        }
    }

    static func withReps(_ reps: ClosedRange<Int>, _ targets: [SetTarget]) -> [SetTarget] {
        targets.map { target in
            var result = target
            result.minReps = reps.lowerBound
            result.maxReps = reps.upperBound
            return result
        }
    }

    static func withRepsLeft(_ repsLeft: Int, _ targets: [SetTarget]) -> [SetTarget] {
        targets.map { target in
            var result = target
            result.rirTarget = repsLeft
            return result
        }
    }

    /// The reps every set asks for, or nil when they differ or a set asks for none.
    static func reps(_ targets: [SetTarget]) -> ClosedRange<Int>? {
        let ranges = targets.map(range)
        guard let first = ranges.first ?? nil, ranges.allSatisfy({ $0 == first }) else { return nil }
        return first
    }

    private static func range(_ target: SetTarget) -> ClosedRange<Int>? {
        guard let low = target.minReps ?? target.maxReps, let high = target.maxReps ?? target.minReps else { return nil }
        return min(low, high)...max(low, high)
    }

    /// The reps every set leaves in reserve, or nil when they differ or none is asked for.
    static func repsLeft(_ targets: [SetTarget]) -> Int? {
        guard let first = targets.first?.effectiveRIRTarget, targets.allSatisfy({ $0.effectiveRIRTarget == first }) else { return nil }
        return first
    }

    // MARK: - Words

    /// "8–12", or "8".
    static func text(_ reps: ClosedRange<Int>) -> String {
        reps.lowerBound == reps.upperBound ? reps.lowerBound.formatted() : Format.repRange(reps.lowerBound, reps.upperBound)
    }

    /// "3 × 8–12", or "3 sets" when the sets ask for different reps.
    static func text(_ targets: [SetTarget]) -> String {
        guard let reps = reps(targets) else { return Format.sets(Double(targets.count)) }
        return "\(targets.count.formatted()) × \(text(reps))"
    }
}

extension WorkoutTemplateModel {
    /// The workout as it is trained in the 1-based `round`, before any easier round's cut.
    func asTrained(inRound round: Int) -> WorkoutTemplateModel {
        var result = self
        for index in result.exercises.indices {
            result.exercises[index].setTargets = result.exercises[index].setTargets(forMicrocycle: round)
        }
        return result
    }

    /// Its working sets.
    var plannedSets: Int { exercises.reduce(0) { $0 + $1.setTargets.count } }
}
