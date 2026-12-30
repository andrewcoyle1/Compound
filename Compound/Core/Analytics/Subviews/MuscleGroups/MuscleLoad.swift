//
//  MuscleLoad.swift
//  Compound
//

import Foundation

/// One muscle's hard sets, week by week. Weeks are rolling seven-day windows, the last ending today.
struct MuscleLoad: Identifiable, Equatable {
    let muscle: Muscles
    /// Oldest first.
    let weekly: [Double]

    var id: Muscles { muscle }
    var sets: Double { weekly.last ?? 0 }
    var tier: MuscleBalanceStatus { MuscleVolume.classify(sets: sets, for: muscle) }
    var isUnderBand: Bool { sets < MuscleVolume.productiveWeeklySets.lowerBound }

    /// How many weeks in a row, this one included, it has been under the band. Weeks before it was
    /// first trained aren't counted.
    var weeksUnderBand: Int {
        weekly.drop { $0 == 0 }
            .reversed()
            .prefix { $0 < MuscleVolume.productiveWeeklySets.lowerBound }
            .count
    }

    /// Every muscle, the most trained this week first.
    static func all(
        sessions: [WorkoutSessionModel],
        exercises: [ExerciseModel],
        calendar: Calendar,
        endDate: Date = Date(),
        weeks: Int = 8
    ) -> [MuscleLoad] {
        let templates = Dictionary(exercises.map { ($0.id, $0) }) { _, last in last }
        let weekly = MuscleVolume.weeklySets(
            sessions: sessions.filter(\.isFinishedWorkout),
            templates: templates,
            calendar: calendar,
            endDate: endDate,
            weeks: weeks
        )
        return Muscles.allCases
            .map { MuscleLoad(muscle: $0, weekly: weekly[$0] ?? []) }
            .sorted { $0.sets != $1.sets ? $0.sets > $1.sets : $0.muscle.name < $1.muscle.name }
    }
}
