//
//  ProgressFigures.swift
//  Compound
//
//  A series' figures in words, in the person's own units.
//

import Foundation

struct ProgressFigures {
    var weightUnit: WeightUnitPreference = .kilograms
    var lengthUnit: LengthUnitPreference = .centimeters
    /// The unit each exercise is shown in.
    var loadUnit: (String) -> ExerciseWeightUnit = { _ in .kilograms }

    func inUnit(_ value: Double, _ unit: ProgressUnit) -> Double {
        switch unit {
        case .bodyWeight: return UnitConversion.convertWeight(value, to: weightUnit)
        case .load(let templateId): return UnitConversion.convertWeight(value, to: loadUnit(templateId))
        case .length: return UnitConversion.convertLength(value, to: lengthUnit)
        case .reps, .percent, .kcal, .grams, .steps: return value
        }
    }

    func label(_ unit: ProgressUnit) -> String {
        switch unit {
        case .bodyWeight: return weightUnit.abbreviation
        case .load(let templateId): return loadUnit(templateId).abbreviation
        case .length: return lengthUnit.measurementAbbreviation
        case .reps: return String(localized: "reps")
        case .percent: return "%"
        case .kcal: return "kcal"
        case .grams: return "g"
        case .steps: return String(localized: "steps")
        }
    }

    private func style(_ unit: ProgressUnit) -> FloatingPointFormatStyle<Double> {
        switch unit {
        case .bodyWeight, .percent: return .number.precision(.fractionLength(1))
        case .load, .length: return .number.precision(.fractionLength(0...1))
        case .reps, .kcal, .grams, .steps: return .number.precision(.fractionLength(0))
        }
    }

    /// "82.4"
    func figure(_ value: Double, _ unit: ProgressUnit) -> String {
        inUnit(value, unit).formatted(style(unit))
    }

    /// "+9", "-2.5", and "0" for a change too small to write.
    func change(_ value: Double, _ unit: ProgressUnit) -> String {
        // So that nothing is written as "-0.0".
        guard !isNothing(value, unit) else { return 0.formatted() }
        return inUnit(value, unit).formatted(style(unit).sign(strategy: .always(includingZero: false)))
    }

    /// A change too small to write.
    func isNothing(_ value: Double, _ unit: ProgressUnit) -> Bool {
        abs(inUnit(value, unit)) < smallest(unit)
    }

    /// "82.4 kg", "17.2%", "2,160 kcal".
    func withUnit(_ value: Double, _ unit: ProgressUnit) -> String { withLabel(figure(value, unit), unit) }

    /// "-2.5 kg"
    func changeWithUnit(_ value: Double, _ unit: ProgressUnit) -> String { withLabel(change(value, unit), unit) }

    /// The space holds the two together where a line breaks.
    private func withLabel(_ figure: String, _ unit: ProgressUnit) -> String {
        switch unit {
        case .percent: return figure + label(unit)
        case .steps: return figure
        default: return "\(figure)\u{00A0}\(label(unit))"
        }
    }

    private func smallest(_ unit: ProgressUnit) -> Double {
        switch unit {
        case .bodyWeight, .percent, .load, .length: return 0.05
        case .reps, .kcal, .grams, .steps: return 0.5
        }
    }

    /// The least a chart's axis covers, so that a flat line isn't drawn as a cliff.
    func leastSpan(_ unit: ProgressUnit) -> Double {
        switch unit {
        case .bodyWeight, .load, .length, .percent: return 2
        case .reps: return 4
        case .kcal: return 400
        case .grams: return 40
        case .steps: return 2000
        }
    }
}
