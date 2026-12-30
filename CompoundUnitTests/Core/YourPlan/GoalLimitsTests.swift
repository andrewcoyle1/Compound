//
//  GoalLimitsTests.swift
//  CompoundUnitTests
//

import Testing
import Foundation
@testable import Compound

/// How far and how fast a goal may be set.
struct GoalLimitsTests {

    private func limits(_ weightKg: Double, heightCm: Double? = 180, unit: WeightUnitPreference = .kilograms) -> GoalLimits {
        GoalLimits(weightKg: weightKg, heightCm: heightCm, unit: unit)
    }

    /// 18.5 × 1.8² = 59.94 kg.
    @Test("Test Losing Stops Where Underweight Begins")
    func testLowestTarget() {
        let scale = limits(80).targetScale(.loseWeight)
        #expect(scale.range.lowerBound == 60)
        #expect(scale.range.upperBound == 79.5)
    }

    @Test("Test Losing Is Not Offered Near Underweight")
    func testCannotLose() {
        #expect(!limits(60).canLose)
        #expect(!limits(55).canLose)
        #expect(limits(62).canLose)
        #expect(limits(55, heightCm: nil).canLose)
    }

    @Test("Test Every Default Is A Mark On Its Own Ruler", arguments: [WeightUnitPreference.kilograms, .pounds], [48.0, 61, 80, 131.7])
    func testDefaults(unit: WeightUnitPreference, weightKg: Double) {
        let limits = limits(weightKg, heightCm: 160, unit: unit)
        for objective in [OverarchingObjective.loseWeight, .gainWeight] where objective == .gainWeight || limits.canLose {
            let target = limits.defaultTargetKg(objective)
            #expect(limits.targetScale(objective).range.contains(limits.inUnit(target).rounded(toPlaces: 6)))
            #expect(objective == .loseWeight ? target < weightKg : target > weightKg)
            let rate = limits.inUnit(limits.defaultRateKg(objective)).rounded(toPlaces: 6)
            let scale = limits.rateScale(objective).range
            #expect(rate >= scale.lowerBound - 1e-6 && rate <= scale.upperBound + 1e-6)
        }
    }

    @Test("Test Each Pace Reads Back As Itself")
    func testPaces() {
        for weightKg in [62.0, 80, 100] {
            let limits = limits(weightKg)
            #expect(limits.pace(limits.rateKg(.gentle, .loseWeight), .loseWeight) == .gentle)
            #expect(limits.pace(limits.rateKg(.steady, .loseWeight), .loseWeight) == .steady)
            #expect(limits.pace(limits.rateKg(.steady, .gainWeight), .gainWeight) == .steady)
        }
        #expect(limits(70).pace(0.7, .loseWeight) == .hard)
    }

    /// The pace is never past the most the app sets, whatever the weight.
    @Test("Test The Fastest Rate Has A Limit In Kilograms")
    func testFastestRate() {
        #expect(limits(200).rateScale(.loseWeight).range.upperBound <= GoalTimeline.absoluteMaximumKg + 1e-6)
    }
}

private extension Double {
    func rounded(toPlaces places: Int) -> Double {
        let scale = pow(10, Double(places))
        return (self * scale).rounded() / scale
    }
}
