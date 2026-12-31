//
//  BlockWords.swift
//  Compound
//

import Foundation

/// What is said of a block that is done, the same on every screen that shows one.
enum BlockWords {

    /// "17 of 18 workouts"
    static func workouts(_ block: FinishedBlock) -> String {
        String(localized: "\(block.done) of \(block.planned) workouts")
    }

    /// "Round 5: 2 workouts, 33 sets, one skipped"
    static func round(_ number: Int, of block: FinishedBlock) -> String {
        guard block.rounds.indices.contains(number - 1) else { return "" }
        let round = block.rounds[number - 1]
        var parts: [String] = []
        if round.done > 0 {
            parts.append(String(localized: "\(round.done) workouts"))
            parts.append(Format.sets(Double(round.sets)))
        }
        if round.skipped > 0 { parts.append(String(localized: "\(round.skipped) skipped")) }
        return String(localized: "Round \(number): \(parts.joined(separator: ", "))")
    }

    /// "Nov 16 to today"
    static func dates(from start: Date, to end: Date, now: Date = Date(), calendar: Calendar = .current) -> String {
        let first = day(start)
        return calendar.isDate(end, inSameDayAs: now)
            ? String(localized: "\(first) to today")
            : String(localized: "\(first) to \(day(end))")
    }

    static func day(_ date: Date) -> String { date.formatted(.dateTime.month(.abbreviated).day()) }

    /// "6 rounds in 5 weeks"
    static func length(_ block: FinishedBlock, calendar: Calendar = .current) -> String {
        let days = calendar.dateComponents([.day], from: block.startedAt, to: block.endedAt).day ?? 0
        let rounds = String(localized: "\(block.rounds.count) rounds")
        return String(localized: "\(rounds) in \(String(localized: "\(max(1, Int((Double(days) / 7).rounded(.up)))) weeks"))")
    }
}

// MARK: - What moved

extension BlockWords {

    /// A best set as a big figure and what goes beside it: "80" and "kg × 8", or "12" and "reps".
    static func figure(_ best: BlockLift.Best, unit: ExerciseWeightUnit) -> (value: String, unit: String) {
        guard let kilograms = best.kilograms else {
            return (best.reps.formatted(), String(localized: "reps"))
        }
        let weight = UnitConversion.convertWeight(kilograms, to: unit).formatted(.number.precision(.fractionLength(0...1)))
        return (weight, "\(unit == .pounds ? "lb" : "kg") × \(best.reps.formatted())")
    }

    /// "80 kg × 8"
    static func set(_ best: BlockLift.Best, unit: ExerciseWeightUnit) -> String {
        guard let kilograms = best.kilograms else { return Format.reps(best.reps) }
        return "\(Format.weight(kg: kilograms, unit: unit)) × \(best.reps.formatted())"
    }

    /// "was 75 kg × 8", or "the same".
    static func change(_ lift: BlockLift, unit: ExerciseWeightUnit) -> String {
        lift.isTheSame ? String(localized: "the same") : String(localized: "was \(Self.set(lift.first, unit: unit))")
    }
}
