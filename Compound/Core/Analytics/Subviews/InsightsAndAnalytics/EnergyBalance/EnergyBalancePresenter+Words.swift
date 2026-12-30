//
//  EnergyBalancePresenter+Words.swift
//  Compound
//

import Foundation

/// What the balance says. Under and over are always words, never a sign or a color alone, and nothing here
/// asks anybody to make up for a day.
extension EnergyBalancePresenter {

    struct Note: Identifiable {
        let symbol: String
        let title: String
        var detail: String?
        var method: MethodInfo?

        var id: String { title }
    }

    // MARK: - The top

    var subtitle: String {
        if let pickedDays { return isOneDay ? dayName(pickedDays[0]) : range(pickedDays) }
        if span == .days, weekStart != nil { return range(days) }
        if split != nil { return String(localized: "since your new goal") }
        switch span {
        case .days: return String(localized: "the last 7 full days")
        case .weeks: return String(localized: "the last 7 weeks")
        case .months: return String(localized: "the last 3 months")
        }
    }

    func dayName(_ day: Date) -> String {
        day.formatted(.dateTime.weekday(.wide).month(.abbreviated).day())
    }

    func range(_ days: [Date]) -> String {
        guard let first = days.first, let last = days.last else { return "" }
        return (first..<last).formatted(.interval.month(.abbreviated).day())
    }

    func whole(_ value: Double) -> String { abs(value).formatted(.number.precision(.fractionLength(0))) }

    /// "kcal under a day"
    func unit(_ stretch: BalanceStretch) -> String {
        if isOneDay { return stretch.gap > 0 ? String(localized: "kcal over") : String(localized: "kcal under") }
        if isLearning { return stretch.gap > 0 ? String(localized: "kcal over, roughly") : String(localized: "kcal under, roughly") }
        return stretch.gap > 0 ? String(localized: "kcal over a day") : String(localized: "kcal under a day")
    }

    /// "400 under"
    func amount(_ gap: Double) -> String {
        gap > 0 ? String(localized: "\(whole(gap)) over") : String(localized: "\(whole(gap)) under")
    }

    var plannedText: String? {
        guard goal != nil, let planned = (shown ?? whole)?.planned else { return nil }
        guard abs(planned) >= 25 else { return String(localized: "You planned to come out even") }
        return String(localized: "You planned \(amount(planned))")
    }

    /// The line under the figure.
    func caption(_ stretch: BalanceStretch) -> String {
        if isOneDay {
            guard let whole, stretch.gap > 0 else { return plannedText ?? "" }
            if isAboutEven(whole) { return String(localized: "And the week is still about even") }
            return whole.gap < 0 ? String(localized: "And the week is still under") : String(localized: "The week is over too")
        }
        if isLearning { return String(localized: "Your burn is a guess from your size for now") }
        if isAboutEven(stretch) { return String(localized: "That's about even") }
        if picked == nil, let split, let before = log.stretch(split.before) {
            return String(localized: "Before it, \(amount(before.gap))")
        }
        let from = String(localized: "From \(String(localized: "\(stretch.counted) days"))")
        guard picked == nil, isTodayWaiting else { return from }
        return "\(from). \(String(localized: "Today isn't over yet"))"
    }

    /// Why a picked bar has nothing to show.
    var missingText: String {
        guard isOneDay, let picked else { return String(localized: "Too few full days in that week") }
        switch log.food.day(picked) {
        case .half(let kcal): return String(localized: "\(Format.kcal(kcal)) looks half logged, so it's left out")
        case .leftOut where log.food.isInBreak(picked): return String(localized: "You were taking a break")
        case .leftOut: return String(localized: "You said it isn't all there")
        case .nothing, .full, .fast: return String(localized: "Left out. It isn't a day of eating nothing")
        }
    }

    // MARK: - The bars

    /// Under a bar: the day's letter, or the month where one begins.
    func label(_ index: Int, in bars: [[Date]]) -> String? {
        guard let first = bars[index].first else { return nil }
        if span == .days { return first.formatted(.dateTime.weekday(.narrow)) }
        if index == bars.count - 1 { return String(localized: "Now") }
        let month = calendar.component(.month, from: first)
        guard index == 0 || bars[index - 1].first.map({ calendar.component(.month, from: $0) }) != month else { return nil }
        // The one beside "Now" would run into it.
        return index == bars.count - 2 ? nil : first.formatted(.dateTime.month(.abbreviated))
    }

    /// "December 25, 920 over", for somebody who can't see the bars.
    func spoken(_ days: [Date]) -> String {
        guard let first = days.first else { return "" }
        let name = days.count == 1 ? first.formatted(.dateTime.weekday(.wide).month(.wide).day()) : range(days)
        guard let stretch = stretch(ofBar: days) else { return "\(name), \(String(localized: "left out"))" }
        return "\(name), \(amount(stretch.gap))"
    }

    // MARK: - What it means

    var weightNote: Note? {
        guard let weeklyKg else { return nil }
        let weight = Format.weight(kg: abs(weeklyKg), unit: weightUnit, maximumFractionDigits: 1)
        return Note(
            symbol: Symbol.scaleWeight,
            title: weeklyKg > 0 ? String(localized: "About \(weight) up a week") : String(localized: "About \(weight) down a week"),
            detail: String(localized: "On paper, if the next weeks look like this"),
            method: .energyDensity
        )
    }

    var evenNote: Note? {
        guard let whole, !isLearning, let giveOrTake, isAboutEven(whole) else { return nil }
        return Note(
            symbol: Symbol.info,
            title: String(localized: "Give or take \(self.whole(giveOrTake))"),
            detail: String(localized: "Your burn is an estimate, so small gaps mean nothing."),
            method: .adaptiveExpenditure
        )
    }

    /// How it sits with their goal. Over is never a warning to somebody gaining.
    var goalNote: Note? {
        guard let whole else { return nil }
        guard let goal else {
            return Note(symbol: Symbol.shown, title: String(localized: "Just so you know"), detail: String(localized: "No target, so no right or wrong."))
        }
        guard !isLearning else { return nil }
        switch goal.objective {
        case .maintain:
            guard isAboutEven(whole) else {
                return Note(symbol: Symbol.hold, title: String(localized: "Up and down is fine"), detail: String(localized: "Only the average matters when you hold."))
            }
            return Note(
                symbol: Symbol.selected, title: String(localized: "You planned to hold"),
                detail: String(localized: "So this is right where you want it.")
            )
        case .gainWeight:
            guard whole.gap > 0 else { return nil }
            return Note(symbol: Symbol.selected, title: String(localized: "Over is the plan"), detail: String(localized: "So nothing here is a warning."))
        case .loseWeight:
            guard isOnPlan, let plannedText else { return nil }
            return Note(symbol: Symbol.selected, title: plannedText, detail: String(localized: "And that's about where you are."))
        }
    }

    var breakNotes: [Note] {
        guard breakDays > 0 else { return [] }
        return [
            Note(
                symbol: Symbol.pause, title: String(localized: "Your break is left out"),
                detail: String(localized: "Days with nothing logged aren't days of eating nothing.")
            ),
            Note(
                symbol: Symbol.calories, title: String(localized: "Your burn waited"),
                detail: String(localized: "It picks up from where you stopped."), method: .adaptiveExpenditure
            )
        ]
    }

    var splitNote: Note? {
        guard let split, picked == nil, let begun = split.after.first else { return nil }
        return Note(
            symbol: Symbol.goal,
            title: String(localized: "Split where your goal changed"),
            detail: String(localized: "\(begun.formatted(.dateTime.month(.wide).day())). Before and after aren't mixed.")
        )
    }

    /// A row that leads to the plan beside what they did, while the two are apart.
    var showsAgainstPlan: Bool {
        guard let goal, goal.objective != .maintain, let whole, whole.planned != nil, !isLearning, picked == nil else { return false }
        return !isOnPlan
    }

    // MARK: - Beside the plan

    var againstPlanTitle: String {
        guard let whole, let planned = whole.planned else { return "" }
        guard planned * whole.gap > 0 else { return String(localized: "Not the way you planned") }
        let share = whole.gap / planned
        if share > 1 { return String(localized: "More than you planned") }
        return share < 0.6 && share > 0.4 ? String(localized: "Half of what you planned") : String(localized: "Less than you planned")
    }

    func underOrOver(_ gap: Double) -> String { gap > 0 ? String(localized: "over a day") : String(localized: "under a day") }

    var tippingNote: Note? {
        guard let tippingDay else { return nil }
        return Note(
            symbol: Symbol.calendar, title: String(localized: "Most of it is one day"),
            detail: String(localized: "Without \(dayName(tippingDay)) you'd be on plan.")
        )
    }

    // MARK: - When the scale disagrees

    var disagreementDetail: String {
        guard let disagreement else { return "" }
        let gap = amount(disagreement.gap)
        guard disagreement.isOpposite else { return String(localized: "\(gap) a day, but your weight held.") }
        return disagreement.changeKg > 0
            ? String(localized: "\(gap) a day, but your weight went up.")
            : String(localized: "\(gap) a day, but your weight went down.")
    }

    var actionTitle: String { weighsIn ? String(localized: "Weigh In") : String(localized: "Log Food") }
}
