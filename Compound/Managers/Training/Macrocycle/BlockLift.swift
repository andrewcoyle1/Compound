//
//  BlockLift.swift
//  Compound
//

import Foundation

/// One exercise's heaviest set the first and the last time it was done in a block. Shown as it is, with no
/// word on whether the change is a real one.
struct BlockLift: Identifiable, Equatable {

    struct Best: Equatable, Comparable {
        /// Nothing when only the person was lifted.
        let kilograms: Double?
        let reps: Int

        static func < (first: Best, second: Best) -> Bool {
            let (one, other) = (first.kilograms ?? 0, second.kilograms ?? 0)
            return one == other ? first.reps < second.reps : one < other
        }
    }

    let id: String
    let name: String
    let first: Best
    let last: Best

    var isTheSame: Bool { first == last }

    /// The exercises done at least twice between two times, those with most sets first. An easy round is
    /// lighter on purpose, so it is left out.
    static func lifts(in block: FinishedBlock, sessions: [WorkoutSessionModel]) -> [BlockLift] {
        lifts(mesocycleIds: [block.mesocycleId], from: block.startedAt, to: block.endedAt, sessions: sessions)
    }

    static func lifts(mesocycleIds: Set<String>, from start: Date, to end: Date, sessions: [WorkoutSessionModel]) -> [BlockLift] {
        struct Trail {
            var name: String
            var first: Best
            var last: Best
            var times = 1
            var sets: Int
        }
        let done = sessions
            .filter { session in
                guard let endedAt = session.endedAt, let id = session.mesocycleId else { return false }
                return session.isFinishedWorkout && session.isDeload != true && mesocycleIds.contains(id)
                    && endedAt >= start && endedAt <= end
            }
            .sorted { $0.dateCreated < $1.dateCreated }
        var trails: [String: Trail] = [:]
        for session in done {
            for exercise in session.exercises {
                guard let best = best(of: exercise) else { continue }
                guard var trail = trails[exercise.templateId] else {
                    trails[exercise.templateId] = Trail(name: exercise.name, first: best, last: best, sets: exercise.loggedSetCount)
                    continue
                }
                trail.name = exercise.name
                trail.last = best
                trail.times += 1
                trail.sets += exercise.loggedSetCount
                trails[exercise.templateId] = trail
            }
        }
        return trails
            .filter { $0.value.times > 1 }
            .sorted { $0.value.sets == $1.value.sets ? $0.key < $1.key : $0.value.sets > $1.value.sets }
            .map { BlockLift(id: $0.key, name: $0.value.name, first: $0.value.first, last: $0.value.last) }
    }

    private static func best(of exercise: WorkoutExerciseModel) -> Best? {
        exercise.sets
            .filter { !$0.isWarmup && !$0.isSubSet && $0.completedAt != nil }
            .compactMap { set -> Best? in
                // A level is no weight, and its reps alone would read as going down when it goes up.
                guard let reps = set.reps, reps > 0, set.level == nil else { return nil }
                return Best(kilograms: set.loadKg.flatMap { $0 > 0 ? $0 : nil }, reps: reps)
            }
            .max()
    }
}
