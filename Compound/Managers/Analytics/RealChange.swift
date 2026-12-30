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

    /// Whether two estimates of one figure differ by more than their own uncertainty: the 80% interval
    /// of their difference leaves out zero. The two are taken as independent.
    static func isReal(change: Double, firstSD: Double, lastSD: Double) -> Bool {
        abs(change) > ExpenditureEstimate.eightyPercentZ * (firstSD * firstSD + lastSD * lastSD).squareRoot()
    }

    /// The same for the weight trend. Each end is taken to be as unsure as one weigh-in there, which is
    /// the careful side: the trend is surer than any one of its weigh-ins.
    static func isRealWeight(firstKg: Double, lastKg: Double) -> Bool {
        isReal(
            change: lastKg - firstKg,
            firstSD: WeighInNoise.variance(levelKg: firstKg).squareRoot(),
            lastSD: WeighInNoise.variance(levelKg: lastKg).squareRoot()
        )
    }
}
