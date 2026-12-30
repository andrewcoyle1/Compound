//
//  WeekStoryTarget.swift
//  Compound
//
//  The story's last chapter: what happens to the calorie target. The rules are `TargetProposal`'s; this
//  only says them.
//

import Foundation

enum WeekStoryTarget: Equatable {
    /// A new figure to take or leave.
    case change(TargetProposal)
    /// Eating well over it, so it stays.
    case overTarget(AdherenceNote)
    /// Not enough logged yet to work out what the user burns.
    case learning
    case same

    init(proposal: TargetProposal?, note: AdherenceNote?, estimate: ExpenditureEstimate) {
        if let proposal {
            self = .change(proposal)
        } else if let note {
            self = .overTarget(note)
        } else if estimate.source == .prior {
            self = .learning
        } else {
            self = .same
        }
    }

    /// "150 less than last week. You burn about 2,640 a day, and your target moves by 150 at most each week."
    static func reason(for proposal: TargetProposal) -> String {
        let step = (proposal.proposedTargetKcal - proposal.currentTargetKcal).rounded()
        let burned = whole(proposal.expenditureKcal)
        let change = step < 0
            ? String(localized: "\(whole(-step)) less than last week.")
            : String(localized: "\(whole(step)) more than last week.")
        let why = abs(step) >= TargetProposal.maximumStepKcal
            ? String(localized: "You burn about \(burned) a day, and your target moves by \(whole(TargetProposal.maximumStepKcal)) at most each week.")
            : String(localized: "You burn about \(burned) a day.")
        return "\(change) \(why)"
    }

    /// "245 g, was 275 g", or "165 g, no change".
    static func macro(_ new: Double, was old: Double) -> String {
        new.rounded() == old.rounded()
            ? String(localized: "\(Format.grams(new)), no change")
            : String(localized: "\(Format.grams(new)), was \(Format.grams(old))")
    }

    static func whole(_ value: Double) -> String {
        value.formatted(.number.precision(.fractionLength(0)))
    }
}

extension [DailyMacroTarget] {
    /// The mean day, for a plan whose days differ.
    var average: DailyMacroTarget? {
        guard !isEmpty else { return nil }
        let mean = { (amount: KeyPath<DailyMacroTarget, Double>) in reduce(0) { $0 + $1[keyPath: amount] } / Double(count) }
        return DailyMacroTarget(
            calories: mean(\.calories),
            proteinGrams: mean(\.proteinGrams),
            carbGrams: mean(\.carbGrams),
            fatGrams: mean(\.fatGrams)
        )
    }
}
