//
//  ExerciseModelDetailStats.swift
//  Compound
//

import Foundation

/// What an exercise's page shows of its past, from the logged sessions that included it. Built once per load.
struct ExerciseModelDetailStats {

    struct Performance: Identifiable {
        var id: String { sessionId }
        let sessionId: String
        let date: Date
        let workoutName: String
        let workingSets: Int
        let totalReps: Int
        let volumeKg: Double
        let bestOneRMKg: Double
        /// The heaviest working set, as its load (`WorkoutSetModel.loadKg`) and the reps achieved at it.
        let heaviestWeightKg: Double
        let repsAtHeaviest: Int
        /// The working sets as they were logged.
        var sets: [WorkoutSetModel] = []
        var trackingMode: TrackingMode = .weightReps
    }

    var performances: [Performance] = []

    var totalSets: Int = 0
    var totalReps: Int = 0
    var totalVolumeKg: Double = 0

    /// The heaviest single working set ever logged, as its load, and the session it happened in.
    var heaviestSetKg: Double = 0
    var repsAtHeaviestSet: Int = 0
    var heaviestSetDate: Date?

    var bestOneRMKg: Double = 0

    var isEmpty: Bool { performances.isEmpty }

    /// Most recent first, which is the order the History tab reads in.
    var mostRecentFirst: [Performance] {
        performances.sorted { $0.date > $1.date }
    }

    static func make(from sessions: [WorkoutSessionModel], templateId: String) -> ExerciseModelDetailStats {
        var stats = ExerciseModelDetailStats()

        for session in sessions where session.endedAt != nil {
            let date = session.endedAt ?? session.dateCreated

            for exercise in session.exercises where exercise.templateId == templateId {
                let workingSets = exercise.loggedWorkingSets
                guard !workingSets.isEmpty else { continue }

                var performance = performance(
                    sessionId: session.id,
                    date: date,
                    workoutName: session.name,
                    sets: workingSets
                )
                performance.sets = workingSets.filter { !$0.isSubSet }
                performance.trackingMode = exercise.trackingMode
                stats.accumulate(performance)
            }
        }

        return stats
    }

    private static func performance(
        sessionId: String,
        date: Date,
        workoutName: String,
        sets: [WorkoutSetModel]
    ) -> Performance {
        var reps = 0
        var volume: Double = 0
        var bestOneRM: Double = 0
        var heaviest: Double = 0
        var repsAtHeaviest = 0

        for set in sets {
            reps += set.reps ?? 0
            // Volume as everywhere else (`WorkoutSetModel.volumeKg`): a `both` row and a dumbbell
            // in each hand count twice, drops and mini-sets count, assistance does not.
            volume += set.volumeKg ?? 0

            // A record is a set of its own done for at least one rep: a drop is lighter by design,
            // and a set saved with no reps was not lifted.
            guard !set.isSubSet, let setReps = set.reps, setReps >= 1,
                  let weight = set.loadKg, weight > 0 else { continue }
            bestOneRM = max(bestOneRM, ExerciseOneRMAggregator.estimated1RM(of: set) ?? 0)
            // At equal weight the set with more reps is the better one.
            if weight > heaviest || (weight == heaviest && setReps > repsAtHeaviest) {
                heaviest = weight
                repsAtHeaviest = setReps
            }
        }

        return Performance(
            sessionId: sessionId,
            date: date,
            workoutName: workoutName,
            // A left and a right are one set; a drop or mini-set is part of its set.
            workingSets: sets.filter { !$0.isSubSet }.pairedSetCount,
            totalReps: reps,
            volumeKg: volume,
            bestOneRMKg: bestOneRM,
            heaviestWeightKg: heaviest,
            repsAtHeaviest: repsAtHeaviest
        )
    }

    private mutating func accumulate(_ performance: Performance) {
        performances.append(performance)
        totalSets += performance.workingSets
        totalReps += performance.totalReps
        totalVolumeKg += performance.volumeKg
        bestOneRMKg = max(bestOneRMKg, performance.bestOneRMKg)

        if performance.heaviestWeightKg > heaviestSetKg
            || (performance.heaviestWeightKg == heaviestSetKg && performance.repsAtHeaviest > repsAtHeaviestSet) {
            heaviestSetKg = performance.heaviestWeightKg
            repsAtHeaviestSet = performance.repsAtHeaviest
            heaviestSetDate = performance.date
        }
    }
}
