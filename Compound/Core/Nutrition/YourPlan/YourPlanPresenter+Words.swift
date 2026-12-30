//
//  YourPlanPresenter+Words.swift
//  Compound
//

import Foundation

/// What the plan says about itself. Where weight is hidden, no kilograms and nothing that gives them away.
extension YourPlanPresenter {

    // MARK: - Under the title

    var title: String {
        stage == .proposal ? String(localized: "A New Target") : String(localized: "Your Plan")
    }

    var subtitle: String {
        switch stage {
        case .noWeight: return ""
        case .proposal: return String(localized: "from this week's weigh-ins and food")
        case .first: return String(localized: "from what you told us")
        case .plan, .changed, .saved:
            if isWeightHidden { return String(localized: "weight is hidden") }
            return aim
        }
    }

    /// "to 81 kg, around January 27".
    private var aim: String {
        guard draft.objective != .maintain else {
            return weightKg.map { String(localized: "staying around \(weight($0))") } ?? ""
        }
        guard let arrival else { return String(localized: "to \(weight(draft.targetKg))") }
        return String(localized: "to \(weight(draft.targetKg)), around \(day(arrival))")
    }

    /// "January 27", with the year once it is more than a year away.
    func day(_ date: Date) -> String {
        let isFar = date.timeIntervalSince(now()) > 330 * 86_400
        return date.formatted(isFar ? .dateTime.month(.wide).day().year() : .dateTime.month(.wide).day())
    }

    func weight(_ kilograms: Double) -> String { Format.weight(kg: kilograms, unit: unit) }

    /// "0.4", as the ruler has it.
    func rateFigure(_ value: Double) -> String { value.formatted(.number.precision(.fractionLength(1...2))) }

    private func rateWords(_ kilograms: Double) -> String { "\(rateFigure(limits.inUnit(kilograms))) \(unit.abbreviation)" }

    // MARK: - The sum

    var burnTitle: String {
        isLearning ? String(localized: "You burn, about") : String(localized: "You burn")
    }

    var burnDetail: String {
        if stage == .proposal, let sum, let before = plan?.tdeeEstimate {
            let change = sum.burnKcal - Int(before.rounded())
            if change > 0 { return String(localized: "\(change.formatted()) more than before") }
            if change < 0 { return String(localized: "\((-change).formatted()) less than before") }
            return String(localized: "the same as before")
        }
        let isMeasured = estimate.map { !$0.isProvisional && $0.source == .adaptive } ?? false
        return isMeasured ? String(localized: "from your last 4 weeks") : String(localized: "from size and activity")
    }

    func lessTitle(_ sum: YourPlanSum) -> String {
        if sum.lessKcal > 0 { return String(localized: "Eat less by") }
        return sum.lessKcal < 0 ? String(localized: "And eat more") : String(localized: "Nothing off")
    }

    /// What the difference is for. When it no longer comes to the goal's pace, it says what it does come to.
    func lessDetail(_ sum: YourPlanSum) -> String {
        let wanted = draft.signedRateKg
        let isOnPace = abs(sum.weeklyChangeKg - wanted) * EnergyDensity.conventionalKcalPerKg / 7 < 75
        if isWeightHidden { return isOnPace ? String(localized: "on pace") : String(localized: "off your pace") }
        guard isOnPace else { return String(localized: "about \(rateWords(abs(sum.weeklyChangeKg))) a week") }
        switch draft.objective {
        case .loseWeight: return String(localized: "to lose \(rateWords(draft.rateKg)) a week")
        case .maintain: return String(localized: "to stay as you are")
        case .gainWeight: return String(localized: "to gain \(rateWords(draft.rateKg)) a week")
        }
    }

    // MARK: - The week

    var daysTitle: String {
        draft.distribution == .varied ? String(localized: "More on \(highDays.count) days") : String(localized: "The same every day")
    }

    var daysDetail: String {
        draft.distribution == .varied ? String(localized: "the week adds up the same") : String(localized: "or more when you train")
    }

    // MARK: - What changed

    /// Beside Undo, before saving.
    var changeWords: String {
        guard hasOtherGoal else {
            let isOtherWeek = draft.distribution != start.distribution || draft.highDays != start.highDays
            return isOtherWeek ? String(localized: "same calories, other days") : String(localized: "same calories, split another way")
        }
        if draft.startsFresh, let weightKg, !isWeightHidden { return String(localized: "a new start from \(weight(weightKg))") }
        return draftSum.map(lessDetail) ?? ""
    }

    // MARK: - The suggestion

    var proposalTitle: String { String(localized: "Your goal hasn't changed") }

    var proposalDetail: String {
        guard let proposal else { return "" }
        let isMore = proposal.proposedTargetKcal > proposal.currentTargetKcal
        guard goal?.objective != .maintain, goal != nil, !isWeightHidden else {
            return isMore
                ? String(localized: "You burn more than we thought, so you can eat more and stay on plan.")
                : String(localized: "You burn less than we thought, so staying on plan takes a little less.")
        }
        let target = weight(draft.targetKg)
        return isMore
            ? String(localized: "You burn more than we thought, so you can eat more and still reach \(target).")
            : String(localized: "You burn less than we thought, so reaching \(target) takes a little less.")
    }

    // MARK: - Still learning

    /// The days and weigh-ins it has, of those it needs.
    var learnedDays: Int { min(estimate?.windowDays ?? 0, ExpenditureEngine.Constants.minDays) }
    var learnedWeighIns: Int { min(estimate?.weighInCount ?? 0, ExpenditureEngine.Constants.minWeighIns) }

    /// How far off the formula may be: the spread the estimate itself starts from.
    var giveOrTakeKcal: Int {
        Int(max(ExpenditureFilter.priorSDFloorKcal, ExpenditureFilter.priorSDFraction * burnKcal).rounded())
    }

    // MARK: - The limits

    func limitTitle(_ limit: YourPlanLimit) -> String {
        switch limit {
        case .floor(let kcal): return String(localized: "\(kcal.formatted()) is the lowest we go")
        case .quarter: return String(localized: "A quarter less is the most we take off")
        }
    }

    func limitDetail(_ limit: YourPlanLimit) -> String {
        let burn = Int(burnKcal.rounded()).formatted()
        let why: String
        switch limit {
        case .floor(let kcal):
            why = String(localized: "You burn \(burn), so \(kcal.formatted()) is as low as is sensible without a doctor.")
        case .quarter:
            why = String(localized: "You burn \(burn), and that limit is our own choice.")
        }
        guard let limitedRateKg, !isWeightHidden else { return why }
        let result = String(localized: "It comes to about \(rateWords(limitedRateKg)) a week, not \(rateWords(draft.rateKg)).")
        return "\(why) \(result)"
    }
}

extension ProteinIntake {
    /// One word, for a row of four.
    var shortTitle: String {
        switch self {
        case .low: return String(localized: "Low")
        case .moderate: return String(localized: "Medium")
        case .high: return String(localized: "High")
        case .veryHigh: return String(localized: "Most", comment: "The highest of four amounts of protein")
        }
    }
}

extension PreferredDiet {
    var shortTitle: String {
        switch self {
        case .balanced: return String(localized: "Balanced")
        case .lowFat: return String(localized: "Low Fat")
        case .lowCarb: return String(localized: "Low Carb")
        case .keto: return String(localized: "Keto")
        }
    }

    var shortDetail: String {
        switch self {
        case .balanced: return String(localized: "a bit of both")
        case .lowFat: return String(localized: "more carbs to train on")
        case .lowCarb: return String(localized: "more fat, fewer carbs")
        case .keto: return String(localized: "30 g of carbs")
        }
    }
}
