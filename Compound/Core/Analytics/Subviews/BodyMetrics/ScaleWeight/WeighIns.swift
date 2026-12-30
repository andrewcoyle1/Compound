//
//  WeighIns.swift
//  Compound
//
//  Every weigh-in, and which of them the trend leaves out as a probable typo. Pure.
//

import Foundation

struct WeighIns {
    struct Item: Identifiable, Equatable {
        let entry: BodyMeasurementEntry
        let kilograms: Double
        /// So far off the others that it isn't in the trend (`WeightTrendCalculator.heldOut`).
        let isFarOff: Bool

        var id: String { entry.id }
    }

    struct Month: Identifiable, Equatable {
        let start: Date
        let items: [Item]

        var id: Date { start }
    }

    /// Newest first.
    let items: [Item]

    init(_ entries: [BodyMeasurementEntry], calendar: Calendar = .current) {
        let trend = GoalTimeline.trend(of: entries)
        let data = trend.map { (date: $0.entry.date, value: $0.entry.weightKg ?? 0) }
        let held = WeightTrendCalculator.heldOut(data: data, calendar: calendar)
        items = trend.indices.reversed().map { index in
            Item(entry: trend[index].entry, kilograms: data[index].value, isFarOff: held.contains(index))
        }
    }

    func months(calendar: Calendar = .current) -> [Month] {
        let grouped = Dictionary(grouping: items) { calendar.dateInterval(of: .month, for: $0.entry.date)?.start ?? $0.entry.date }
        return grouped
            .map { Month(start: $0.key, items: $0.value) }
            .sorted { $0.start > $1.start }
    }

    /// What was probably meant, in the unit it was typed in: two figures the wrong way round, a point
    /// in the wrong place, or the other unit. Nil when nothing near `usual` explains it. `usual` is the
    /// weight of the weigh-in nearest to it.
    static func likelyMeant(_ typed: Double, usual: Double) -> Double? {
        guard typed > 0, usual > 0 else { return nil }
        let digits = Array(String(Int((typed * 10).rounded())))
        var guesses = [typed * 10, typed / 10, UnitConversion.kgToLbs(typed), UnitConversion.lbsToKg(typed)]
        for index in digits.indices.dropLast() {
            var swapped = digits
            swapped.swapAt(index, index + 1)
            if let number = Double(String(swapped)) { guesses.append(number / 10) }
        }
        return guesses
            .filter { abs($0 - usual) <= usual * WeighInNoise.grossErrorFraction }
            .min { abs($0 - usual) < abs($1 - usual) }
            .map { ($0 * 10).rounded() / 10 }
    }
}
