//
//  SetRulers.swift
//  Compound
//
//  A set's figures in the units they are shown in, each with its ruler, and writing them back. For the
//  set being done in the tracker, and for one being put right in a finished workout.
//

import Foundation

/// One figure of a set and the ruler under it.
struct StageRuler: Identifiable, Equatable {
    let metric: StageMetric
    /// In the unit shown; `nil` until the set has one.
    let value: Double?
    let scale: RulerScale
    let lastTime: Double?
    let aim: ClosedRange<Double>?
    let unit: String

    var id: StageMetric { metric }

    /// The figure, large: "60", "1:52", "?".
    var figure: String { value.map(text) ?? "?" }

    /// A value as it reads on this ruler.
    func text(_ value: Double) -> String {
        metric == .time ? Format.duration(value) : value.formatted(.number.precision(.fractionLength(0...2)))
    }

    /// So many marks up or down. With nothing yet, the first step picks last time's, or the lightest there is.
    func stepped(by marks: Int) -> Double {
        guard let value else { return lastTime ?? scale.range.lowerBound }
        return scale.value(at: scale.mark(for: value) + marks)
    }

    /// How far apart the marks are: a weight or a rep is worth a wide one.
    var gap: CGFloat {
        switch metric {
        case .weight: 22
        case .reps, .level: 44
        case .distance, .time: 11
        }
    }
}

/// One of the gym's bands, and whether the set uses it.
struct StageBand: Identifiable, Equatable {
    let name: String
    let isOn: Bool

    var id: String { name }
}

struct SetRulers {
    let set: WorkoutSetModel
    let exercise: WorkoutExerciseModel
    /// The weights its equipment makes.
    let step: WeightStep
    let weightUnit: ExerciseWeightUnit
    let distanceUnit: ExerciseDistanceUnit

    /// In the order they are read.
    func all(lastTime last: WorkoutSetModel?) -> [StageRuler] {
        SetKeyboardField.fields(for: set, trackingMode: exercise.trackingMode).compactMap { field in
            switch field {
            case .weight: levels.map { level(of: $0, last: last) } ?? weight(last: last)
            case .reps: reps(last: last)
            case .distance: distance(last: last)
            case .duration: time(last: last)
            }
        }
    }

    /// The set with one figure changed, given in the unit shown.
    func setting(_ metric: StageMetric, to value: Double) -> WorkoutSetModel {
        var changed = set
        switch metric {
        case .weight: changed.weightKg = UnitConversion.convertWeightToKg(value + base, from: weightUnit)
        case .level: changed.level = min(max(1, Int(value.rounded())), levels ?? MachineLevels.range.upperBound)
        case .reps: changed.reps = max(1, Int(value.rounded()))
        case .distance: changed.distanceMeters = UnitConversion.convertDistanceToMeters(value, from: distanceUnit)
        case .time: changed.durationSec = max(1, Int(value.rounded()))
        }
        return changed
    }

    // MARK: - Each one

    /// How many levels the set is picked from; `nil` for one with a weight.
    private var levels: Int? {
        guard exercise.levels != nil || set.level != nil else { return nil }
        return max(exercise.levels ?? MachineLevels.usual, set.level ?? 1)
    }

    private func level(of levels: Int, last: WorkoutSetModel?) -> StageRuler {
        StageRuler(
            metric: .level,
            value: set.level.map(Double.init),
            scale: RulerScale(range: 1...Double(max(levels, 2)), step: 1, marksPerNumber: 1),
            lastTime: last?.level.map(Double.init),
            aim: nil,
            unit: String(localized: "of \(levels)")
        )
    }

    private func weight(last: WorkoutSetModel?) -> StageRuler? {
        let value = shown(set.weightKg)
        guard let scale = Self.weightScale(step, base: base, holding: value) else { return nil }
        return StageRuler(metric: .weight, value: value, scale: scale, lastTime: shown(last?.weightKg), aim: nil, unit: weightUnit.abbreviation)
    }

    /// The weights the equipment makes, less a machine's own weight where that is left out. `nil`
    /// for bands, which are picked by name.
    static func weightScale(_ step: WeightStep, base: Double, holding value: Double?) -> RulerScale? {
        switch step.kind {
        case let .increment(size, lowest, highest):
            let low = lowest - base
            // With no top, room for far more than anyone lifts; the ruler draws only what is in sight.
            let high = max(highest.map { $0 - base } ?? low + size * 400, value ?? low)
            return RulerScale(range: min(low, value ?? low)...high, step: size, marksPerNumber: marksPerNumber(step: size))
        case .list(let weights):
            guard !weights.isEmpty else { return nil }
            return RulerScale(values: weights.map { ($0 - base).roundedToThousandths }, marksPerNumber: 2)
        case .bands:
            return nil
        }
    }

    /// A number every ten where the step divides it a few times, else every fourth mark.
    static func marksPerNumber(step: Double) -> Int {
        let marks = 10 / step
        let isWhole = abs(marks - marks.rounded()) < WeightStep.epsilon
        return isWhole && (2...10).contains(marks.rounded()) ? Int(marks.rounded()) : 4
    }

    private func reps(last: WorkoutSetModel?) -> StageRuler {
        let target = set.isWarmup || set.isSubSet
            ? nil
            : exercise.setTargets.first { $0.setNumber == exercise.workingSetNumber(for: set) }
        let bounds = [target?.minReps, target?.maxReps].compactMap { $0 }.map(Double.init)
        return StageRuler(
            metric: .reps,
            value: set.reps.map(Double.init),
            scale: RulerScale(range: 1...200, step: 1, marksPerNumber: 1),
            lastTime: last?.reps.map(Double.init),
            aim: bounds.min().flatMap { low in bounds.max().map { low...$0 } },
            unit: String(localized: "reps")
        )
    }

    private func distance(last: WorkoutSetModel?) -> StageRuler {
        let shown = { (meters: Double?) in meters.map { UnitConversion.convertDistance($0, to: distanceUnit).roundedToThousandths } }
        return StageRuler(
            metric: .distance,
            value: shown(set.distanceMeters),
            scale: distanceUnit == .miles
                ? RulerScale(range: 0.1...100, step: 0.1, marksPerNumber: 5)
                : RulerScale(range: 10...50_000, step: 10, marksPerNumber: 10),
            lastTime: shown(last?.distanceMeters),
            aim: nil,
            unit: distanceUnit.abbreviation
        )
    }

    private func time(last: WorkoutSetModel?) -> StageRuler {
        StageRuler(
            metric: .time,
            value: set.durationSec.map(Double.init),
            scale: RulerScale(range: 1...10_800, step: 1, marksPerNumber: 10),
            lastTime: last?.durationSec.map(Double.init),
            aim: nil,
            unit: ""
        )
    }

    private var base: Double {
        self.set.machineBaseKg.map { UnitConversion.convertWeight($0, to: weightUnit) } ?? 0
    }

    private func shown(_ weightKg: Double?) -> Double? {
        weightKg.map { (UnitConversion.convertWeight($0, to: weightUnit) - base).roundedToThousandths }
    }
}

/// A figure typed instead of dragged.
enum SetTyping {

    static func entry(for ruler: StageRuler) -> KeypadEntry {
        let value = abs(ruler.value ?? 0)
        return switch ruler.metric {
        case .weight: KeypadEntry(value, fractionDigits: 2)
        case .reps: KeypadEntry(value, fractionDigits: 0, wholeDigits: 3)
        case .level: KeypadEntry(value, fractionDigits: 0, wholeDigits: 2)
        case .distance: KeypadEntry(value, fractionDigits: 2, wholeDigits: 5)
        case .time: KeypadEntry(Double(digits(ofSeconds: Int(value))), fractionDigits: 0)
        }
    }

    /// The figure typed, in the unit shown. `nil` when it was emptied on the way to another number:
    /// the set keeps what it had. `isHelp`: on an assisted machine a number is help, unless the set
    /// already adds weight.
    static func value(of entry: KeypadEntry, metric: StageMetric, isHelp: Bool) -> Double? {
        switch metric {
        case .time:
            let digits = Int(entry.value)
            return Double(digits / 100 * 60 + digits % 100)
        case .weight:
            return isHelp ? -entry.value : entry.value
        case .reps, .distance, .level:
            return entry.value > 0 ? entry.value : nil
        }
    }

    /// 90 seconds are typed "130".
    static func digits(ofSeconds seconds: Int) -> Int { seconds / 60 * 100 + seconds % 60 }
}
