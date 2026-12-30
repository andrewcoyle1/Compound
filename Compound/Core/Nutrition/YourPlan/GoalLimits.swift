//
//  GoalLimits.swift
//  Compound
//

import Foundation

/// What a goal may ask of one person: how far, how fast, and what the pace is called. The rates are
/// `GoalTimeline`'s.
struct GoalLimits: Equatable {
    let weightKg: Double
    let heightCm: Double?
    let unit: WeightUnitPreference

    enum Pace: Equatable {
        case gentle, steady, hard

        var title: String {
            switch self {
            case .gentle: return String(localized: "gentle", comment: "How fast a weight goal is, after 0.4 kg a week")
            case .steady: return String(localized: "steady", comment: "How fast a weight goal is, after 0.4 kg a week")
            case .hard: return String(localized: "hard", comment: "How fast a weight goal is, after 0.4 kg a week")
            }
        }
    }

    static let lowestHealthyBMI: Double = 18.5
    private static let lightestKg: Double = 30
    private static let heaviestKg: Double = 300

    // MARK: - How far

    /// The weight at a BMI of 18.5, where underweight ends. Nil without a height.
    var lowestHealthyKg: Double? {
        guard let heightCm, heightCm.isFinite, heightCm > 0 else { return nil }
        let meters = heightCm / 100
        return Self.lowestHealthyBMI * meters * meters
    }

    /// Losing is offered only while there is a step to take that stays out of underweight.
    var canLose: Bool { losing.lowerBound <= losing.upperBound && inUnit(weightKg) > losing.lowerBound }

    private var targetStep: Double { unit == .kilograms ? 0.5 : 1 }

    private var losing: (lowerBound: Double, upperBound: Double) {
        let lowest = max(lowestHealthyKg ?? 0, Self.lightestKg)
        // Rounded away from today's weight, so that no mark is on the wrong side of it.
        let upper = up(inUnit(weightKg), targetStep) - targetStep
        return (up(inUnit(lowest), targetStep), upper)
    }

    func targetScale(_ objective: OverarchingObjective) -> RulerScale {
        let marks = unit == .kilograms ? 4 : 5
        if objective == .loseWeight, canLose {
            return RulerScale(range: losing.lowerBound...losing.upperBound, step: targetStep, marksPerNumber: marks)
        }
        let lower = down(inUnit(weightKg), targetStep) + targetStep
        return RulerScale(range: lower...max(lower, down(inUnit(Self.heaviestKg), targetStep)), step: targetStep, marksPerNumber: marks)
    }

    /// Somewhere to start from, a twentieth away. Compound's own choice.
    func defaultTargetKg(_ objective: OverarchingObjective) -> Double {
        switch objective {
        case .maintain: return weightKg
        case .loseWeight: return onScale(weightKg * 0.95, targetScale(objective))
        case .gainWeight: return onScale(weightKg * 1.05, targetScale(objective))
        }
    }

    // MARK: - How fast

    var isLean: Bool { GoalTimeline.isLean(weightKg: weightKg, heightCm: heightCm) }

    func rateScale(_ objective: OverarchingObjective) -> RulerScale {
        let step = unit == .kilograms ? 0.05 : 0.1
        let slowest = objective == .gainWeight ? GoalTimeline.gainMinimumPercent : GoalTimeline.lossMinimumPercent
        let fastest = min(kilograms(GoalTimeline.maximumPercent), GoalTimeline.absoluteMaximumKg)
        let lower = max(step, up(inUnit(kilograms(slowest)), step))
        return RulerScale(range: lower...max(lower + step, down(inUnit(fastest), step)), step: step, marksPerNumber: unit == .kilograms ? 2 : 5)
    }

    func defaultRateKg(_ objective: OverarchingObjective) -> Double {
        switch objective {
        case .maintain: return 0
        case .gainWeight: return rateKg(.steady, objective)
        case .loseWeight: return rateKg(.steady, objective)
        }
    }

    /// A pace as a rate, for somebody who doesn't want to see kilograms.
    func rateKg(_ pace: Pace, _ objective: OverarchingObjective) -> Double {
        let percent: Double
        switch (objective, pace) {
        case (.maintain, _): return 0
        case (.gainWeight, .gentle): percent = GoalTimeline.gainMinimumPercent
        case (.gainWeight, .steady): percent = GoalTimeline.gainDefaultPercent
        case (.loseWeight, .gentle): percent = GoalTimeline.lossMinimumPercent
        case (.loseWeight, .steady): percent = isLean ? GoalTimeline.leanLossDefaultPercent : GoalTimeline.lossDefaultPercent
        case (_, .hard): percent = GoalTimeline.maximumPercent
        }
        return onScale(kilograms(percent), rateScale(objective))
    }

    /// Losing under half a percent of your weight a week is gentle, and over three quarters is hard for
    /// somebody lean. Gaining is gentle under a quarter of a percent and hard over a half.
    func pace(_ rateKg: Double, _ objective: OverarchingObjective) -> Pace {
        guard weightKg > 0 else { return .steady }
        let percent = rateKg / weightKg * 100
        // Half a mark either way, so that a rate set to a limit reads as that limit.
        let slack = inKg(unit == .kilograms ? 0.025 : 0.05) / weightKg * 100
        let gentle = objective == .gainWeight ? GoalTimeline.gainDefaultPercent : GoalTimeline.leanLossDefaultPercent
        let hard = objective == .gainWeight
            ? GoalTimeline.gainWarningPercent
            : isLean ? GoalTimeline.leanLossWarningPercent : GoalTimeline.maximumPercent
        if percent < gentle - slack { return .gentle }
        return percent > hard + slack ? .hard : .steady
    }

    // MARK: - Units

    func inUnit(_ kilograms: Double) -> Double { UnitConversion.convertWeight(kilograms, to: unit) }

    func inKg(_ value: Double) -> Double { UnitConversion.convertWeightToKg(value, from: unit) }

    /// The nearest mark, in kilograms.
    func onScale(_ kilograms: Double, _ scale: RulerScale) -> Double {
        inKg(scale.value(at: scale.mark(for: inUnit(kilograms))))
    }

    private func kilograms(_ percent: Double) -> Double { weightKg * percent / 100 }

    // The hair keeps 0.3 ÷ 0.05 = 5.999… from losing a whole step.
    private func up(_ value: Double, _ step: Double) -> Double { (value / step - 1e-6).rounded(.up) * step }

    private func down(_ value: Double, _ step: Double) -> Double { (value / step + 1e-6).rounded(.down) * step }
}
