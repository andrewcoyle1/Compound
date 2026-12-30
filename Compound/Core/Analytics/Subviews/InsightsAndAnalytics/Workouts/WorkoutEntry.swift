//
//  WorkoutEntry.swift
//  Compound
//
//  Created by Cursor on 07/02/2026.
//

import Foundation

/// Represents a completed workout session for list display.
struct WorkoutEntry: Identifiable {
    let id: String
    let date: Date
    let name: String
    let sets: Int
    let volumeKg: Double
    /// The unit the session was lifted in (`WorkoutSessionModel.authorWeightUnit`).
    let volumeUnit: ExerciseWeightUnit
}

extension WorkoutEntry {
    init(session: WorkoutSessionModel) {
        self.init(
            id: session.id,
            date: session.endedAt ?? session.dateCreated,
            name: session.name,
            sets: session.loggedSetCount,
            volumeKg: session.loggedVolumeKg,
            volumeUnit: session.authorWeightUnit
        )
    }
}

extension WorkoutEntry: @MainActor MetricEntry {
    var displayLabel: String {
        "\(date.formatted(.dateTime.day().month().year()))"
    }

    var displayValue: String {
        if volumeKg > 0 {
            return "\(String(localized: "\(sets) sets")) · \(Format.weight(kg: volumeKg, unit: volumeUnit))"
        }
        return String(localized: "\(sets) sets")
    }

    var systemImageName: String {
        "dumbbell.fill"
    }

    func timeSeriesData() -> [MetricTimeSeriesPoint] {
        [MetricTimeSeriesPoint(seriesName: "Sets", date: date, value: Double(sets))]
    }
}
