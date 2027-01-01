//
//  RealChange.swift
//  Compound
//
//  Whether a figure really moved, or only wobbled inside its own give or take. A copy of
//  `maths/src/realChange.ts`, held to it by `contracts/fixtures/progress-parity.json`
//  (`MethodInfo.realChange`).
//

import Foundation

enum RealChange {

    /// The 80% range, for the verdict beside a figure.
    static let usualZ = ExpenditureEstimate.eightyPercentZ
    /// The 95% range, for a change picked out of many: with more looked at, more wobbles pass 80%.
    static let clearZ = 1.96

    /// Whether two estimates of one figure differ by more than their own uncertainty: the 80% interval
    /// of their difference leaves out zero, or that of another `limit`. The two are taken as independent.
    static func isReal(change: Double, firstSD: Double, lastSD: Double, limit: Double = usualZ) -> Bool {
        abs(change) > limit * (firstSD * firstSD + lastSD * lastSD).squareRoot()
    }

    /// The same for the weight trend. Each end is taken to be as unsure as one weigh-in there, which is
    /// the careful side: the trend is surer than any one of its weigh-ins.
    static func isRealWeight(firstKg: Double, lastKg: Double, limit: Double = usualZ) -> Bool {
        isReal(
            change: lastKg - firstKg,
            firstSD: WeighInNoise.variance(levelKg: firstKg).squareRoot(),
            lastSD: WeighInNoise.variance(levelKg: lastKg).squareRoot(),
            limit: limit
        )
    }

    // MARK: - Changes with their verdict

    /// A change with its verdict. Show this change and no other: it is the one that was judged.
    struct Judged: Equatable {
        /// Where the figure stood before.
        let start: Double
        let change: Double
        /// Bigger than its give or take at 80%: the verdict beside a figure.
        let moved: Bool
        /// Bigger than it at 95%: enough to be picked out of many.
        let isClear: Bool
    }

    /// How many workouts, or readings, stand for each end.
    static let readingsPerEnd = 3
    /// The fewest that leave the two ends apart.
    static let leastReadings = 2 * readingsPerEnd
    /// How far apart two tests of one lift land with nothing changed, as a share of it: the median of 32 studies.
    static let liftError = 0.042
    /// The same for reps with nothing on the bar, and never under one rep.
    static let repsError = 0.09
    static let leastRepsError = 1.0
    /// A week stands for its days once this many of them have steps.
    static let leastStepDays = 4
    static let leastStepWeeks = 4

    /// A lift's estimated one-rep max, the best of each workout, oldest first: the last three against the
    /// first three. It is judged as a share, so both ends are geometric means. Nil under six workouts.
    static func lift(_ bests: [Double]) -> Judged? {
        guard bests.count >= leastReadings else { return nil }
        let logs = bests.map { log($0) }
        let (first, last) = ends(logs)
        let error = max(liftError, ownError(logs)) / Double(readingsPerEnd).squareRoot()
        return Judged(
            start: exp(first),
            change: exp(last) - exp(first),
            moved: isReal(change: last - first, firstSD: error, lastSD: error),
            isClear: isReal(change: last - first, firstSD: error, lastSD: error, limit: clearZ)
        )
    }

    /// The same for the most reps in a set with nothing on the bar.
    static func reps(_ bests: [Double]) -> Judged? {
        guard bests.count >= leastReadings else { return nil }
        let (first, last) = ends(bests)
        return endsChange(bests, error: max(repsError * (first + last) / 2, leastRepsError))
    }

    /// One place on the tape, oldest first. Under six readings it is the last against the first, each as
    /// unsure as the tape is there. Nil under two.
    static func tape(_ readings: [Double], at site: TapeSite) -> Judged? {
        guard let first = readings.first, let last = readings.last, readings.count > 1 else { return nil }
        guard readings.count < leastReadings else { return endsChange(readings, error: site.errorCm) }
        return judged(first, last, firstSD: site.errorCm, lastSD: site.errorCm)
    }

    /// Daily steps in one range against the range before. Each side is a list of weeks, and a week the
    /// steps of its counted days. Weeks with under four such days are left out of the means and the
    /// verdict alike. Nil with under four weeks on either side.
    static func steps(before: [[Double]], now: [[Double]]) -> Judged? {
        let earlier = before.filter { $0.count >= leastStepDays }.map(mean)
        let later = now.filter { $0.count >= leastStepDays }.map(mean)
        guard min(earlier.count, later.count) >= leastStepWeeks else { return nil }
        let degrees = Double(earlier.count + later.count - 2)
        return judged(
            mean(earlier),
            mean(later),
            firstSD: standardError(earlier),
            lastSD: standardError(later),
            usual: studentT(usualZ, degrees: degrees),
            clear: studentT(clearZ, degrees: degrees)
        )
    }

    /// Student's t for the same share as `limit`, by its expansion in 1/df (Abramowitz and Stegun 26.7.5).
    static func studentT(_ limit: Double, degrees: Double) -> Double {
        let (cubed, fifth, seventh) = (pow(limit, 3), pow(limit, 5), pow(limit, 7))
        let first = (cubed + limit) / (4 * degrees)
        let second = (5 * fifth + 16 * cubed + 3 * limit) / (96 * pow(degrees, 2))
        let third = (3 * seventh + 19 * fifth + 17 * cubed - 15 * limit) / (384 * pow(degrees, 3))
        return limit + first + second + third
    }

    // MARK: - Shared

    private static func judged(
        _ first: Double,
        _ last: Double,
        firstSD: Double,
        lastSD: Double,
        usual: Double = usualZ,
        clear: Double = clearZ
    ) -> Judged {
        Judged(
            start: first,
            change: last - first,
            moved: isReal(change: last - first, firstSD: firstSD, lastSD: lastSD, limit: usual),
            isClear: isReal(change: last - first, firstSD: firstSD, lastSD: lastSD, limit: clear)
        )
    }

    private static func endsChange(_ values: [Double], error: Double) -> Judged {
        let (first, last) = ends(values)
        let each = max(error, ownError(values)) / Double(readingsPerEnd).squareRoot()
        return judged(first, last, firstSD: each, lastSD: each)
    }

    private static func ends(_ values: [Double]) -> (first: Double, last: Double) {
        (mean(Array(values.prefix(readingsPerEnd))), mean(Array(values.suffix(readingsPerEnd))))
    }

    private static func mean(_ values: [Double]) -> Double {
        values.reduce(0, +) / Double(values.count)
    }

    /// The readings' own error, from how far each lands from the one before: a steady climb adds little to it.
    private static func ownError(_ values: [Double]) -> Double {
        let squares = zip(values, values.dropFirst()).map { ($1 - $0) * ($1 - $0) }
        return (squares.reduce(0, +) / Double(2 * (values.count - 1))).squareRoot()
    }

    private static func standardError(_ values: [Double]) -> Double {
        let middle = mean(values)
        let squares = values.map { ($0 - middle) * ($0 - middle) }.reduce(0, +)
        return (squares / Double(values.count - 1) / Double(values.count)).squareRoot()
    }
}

/// A place on the tape that a published error covers.
enum TapeSite: String, CaseIterable, Decodable {
    case neck, chest, waist, hips, bicep, forearm, wrist, thigh, calf, ankle

    /// How far off one reading is, for someone measuring themselves.
    var errorCm: Double {
        switch self {
        case .neck: return 0.7
        case .chest: return 1.5
        case .waist, .thigh: return 1.2
        case .hips: return 1.1
        case .bicep: return 0.6
        case .forearm, .wrist: return 0.5
        case .calf: return 0.85
        case .ankle: return 0.55
        }
    }
}

extension BodyMeasurementKind {
    /// Nil for the shoulders and the bust: no study was found that says how far off the tape is there.
    var tapeSite: TapeSite? {
        switch self {
        case .neck: return .neck
        case .shoulders, .bust: return nil
        case .chest: return .chest
        case .waist: return .waist
        case .hips: return .hips
        case .leftBicep, .rightBicep: return .bicep
        case .leftForearm, .rightForearm: return .forearm
        case .leftWrist, .rightWrist: return .wrist
        case .leftThigh, .rightThigh: return .thigh
        case .leftCalf, .rightCalf: return .calf
        case .leftAnkle, .rightAnkle: return .ankle
        }
    }
}
