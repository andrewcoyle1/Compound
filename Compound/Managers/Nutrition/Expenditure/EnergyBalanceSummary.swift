//
//  EnergyBalanceSummary.swift
//  Compound
//

import Foundation

/// What the body spent on a day: the adaptive estimate (`ExpenditureEngine`), not the static formula.
/// Which days say what was eaten is `FoodDays`, and the two together are `BalanceLog`.
enum EnergyBalanceSummary {

    /// Each day's expenditure: the engine's estimate for that day where it has one (which is the
    /// formula while it calibrates), the last estimate after its history stops (a logging break
    /// freezes it there), and the formula before it starts.
    static func expenditureLookup(
        history: [ExpenditureEstimate],
        formulaKcal: Double,
        calendar: Calendar
    ) -> (Date) -> Double {
        let byDay = Dictionary(
            history.map { (calendar.startOfDay(for: $0.day), $0.kcal) },
            uniquingKeysWith: { _, later in later }
        )
        let last = history.last.map { (day: calendar.startOfDay(for: $0.day), kcal: $0.kcal) }
        return { date in
            let day = calendar.startOfDay(for: date)
            if let kcal = byDay[day] { return kcal }
            if let last, day > last.day { return last.kcal }
            return formulaKcal
        }
    }

    /// "Last 7 Days · 5 logged": the count the average was taken over.
    static func loggedDaysSubtitle(days: Int) -> String {
        String(localized: "Last 7 Days \u{00B7} \(days) logged")
    }
}
