//
//  LiftWorkout.swift
//  Compound
//

import Foundation

/// One finished workout's sets of one lift. A lift that is in a workout twice has them all together.
struct LiftWorkout: Identifiable {
    struct LoggedSet: Identifiable {
        let set: WorkoutSetModel
        let exercise: WorkoutExerciseModel
        var id: String { self.set.id }
    }

    let session: WorkoutSessionModel
    let sets: [LoggedSet]

    var id: String { session.id }
    var date: Date { session.endedAt ?? session.dateCreated }

    /// The sets that count, without warm-ups and without the drops and mini-sets of another set.
    var workingSets: [LoggedSet] { sets.filter { !$0.set.isWarmup && !$0.set.isSubSet } }

    /// Nil where nothing of it was logged.
    init?(session: WorkoutSessionModel, templateId: String) {
        self.session = session
        sets = session.exercises
            .filter { $0.templateId == templateId }
            .flatMap { exercise in
                exercise.sets.filter { $0.completedAt != nil }.map { LoggedSet(set: $0, exercise: exercise) }
            }
        guard !sets.isEmpty else { return nil }
    }

    /// The set whose estimate is the highest, which is the day's.
    var best: LoggedSet? {
        workingSets
            .compactMap { logged in ExerciseOneRMAggregator.estimated1RM(of: logged.set).map { (logged, $0) } }
            .max { $0.1 < $1.1 }?.0
    }
}

/// The most ever lifted for at least so many reps. What was done, not an estimate.
struct LiftBest: Identifiable {
    /// Compound's own choice of what to show.
    static let repCounts = [1, 5, 8]

    let reps: Int
    let kilograms: Double
    let date: Date
    var id: Int { reps }

    static func bests(in workouts: [LiftWorkout]) -> [LiftBest] {
        // Oldest first, so that a weight matched later keeps the day it was first lifted.
        let sets = workouts.sorted { $0.date < $1.date }.flatMap { workout in
            workout.workingSets.map { (set: $0.set, date: workout.date) }
        }
        return repCounts.compactMap { count in
            var best: LiftBest?
            for logged in sets {
                guard let load = logged.set.loadKg, load > (best?.kilograms ?? 0), let reps = logged.set.reps, reps >= count else { continue }
                best = LiftBest(reps: count, kilograms: load, date: logged.date)
            }
            return best
        }
    }
}
