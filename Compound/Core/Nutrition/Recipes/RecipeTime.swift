//
//  RecipeTime.swift
//  Compound
//

import Foundation

extension RecipeTemplateModel {
    /// Preparing and cooking together. `nil` when neither was filled in.
    var totalMinutes: Double? {
        let known = [prepTimeMins, cookTimeMins].compactMap { $0 }.filter { $0.isFinite && $0 > 0 }
        return known.isEmpty ? nil : known.reduce(0, +)
    }

    /// "35 min · serves 4".
    var summary: String {
        [
            totalMinutes.map(Self.duration),
            String(localized: "serves \(NutritionScaling.servingDivisor(self).formatted(.number.precision(.fractionLength(0...1))))")
        ]
        .compactMap { $0 }
        .joined(separator: " · ")
    }

    static func duration(minutes: Double) -> String {
        Duration.seconds((minutes * 60).clamped(to: 0...360_000, whenNotFinite: 0))
            .formatted(.units(allowed: [.hours, .minutes], width: .abbreviated))
    }

    /// "Ready in 35 min · 15 min to prepare, 20 min to cook", as much of it as is known.
    var timing: String? {
        guard let totalMinutes else { return nil }
        let total = Self.duration(minutes: totalMinutes)
        guard let prep = prepTimeMins, prep > 0, let cook = cookTimeMins, cook > 0 else {
            return String(localized: "Ready in \(total)")
        }
        return String(localized: "Ready in \(total) · \(Self.duration(minutes: prep)) to prepare, \(Self.duration(minutes: cook)) to cook")
    }
}
