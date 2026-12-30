//
//  BalanceLog.swift
//  Compound
//

import Foundation

/// What was eaten against what was burned, over a day or a run of days. Days that say nothing about eating
/// (`FoodDays`) are left out of both sides, and so is today, until it is over.
struct BalanceStretch: Identifiable, Equatable {
    /// Its first day.
    let id: Date
    let dayCount: Int
    /// How many of its days counted.
    let counted: Int
    /// A day's worth, on average.
    let eaten: Double
    let burned: Double
    /// What the diet plan meant a day to come to. Under is negative.
    let planned: Double?

    /// Over is positive.
    var gap: Double { eaten - burned }
}

struct BalanceLog {
    let food: FoodDays
    var plan: DietPlan?
    let now: Date
    let calendar: Calendar

    /// Full days before an average is shown.
    static let enough = 4

    var today: Date { calendar.startOfDay(for: now) }

    func date(_ days: Int, from day: Date) -> Date {
        calendar.date(byAdding: .day, value: days, to: day) ?? day
    }

    func days(from first: Date, count: Int) -> [Date] {
        (0..<max(count, 0)).map { date($0, from: first) }
    }

    /// The last whole days, oldest first.
    func lastDays(_ count: Int) -> [Date] { days(from: date(-count, from: today), count: count) }

    /// Nil where no day in it counts.
    func stretch(_ days: [Date]) -> BalanceStretch? {
        guard let first = days.first else { return nil }
        let counted = days.filter { $0 < today }.compactMap { day in food.day(day).countedKcal.map { (day: day, eaten: $0) } }
        guard !counted.isEmpty else { return nil }
        let planned = counted.compactMap { day in planned(on: day.day) }
        return BalanceStretch(
            id: first,
            dayCount: days.count,
            counted: counted.count,
            eaten: mean(counted.map(\.eaten)),
            burned: mean(counted.map { food.expenditure($0.day) }),
            planned: planned.isEmpty ? nil : mean(planned)
        )
    }

    private func planned(on day: Date) -> Double? {
        guard let target = plan?.day(on: day, calendar: calendar)?.calories, target > 0 else { return nil }
        return target - food.expenditure(day)
    }

    private func mean(_ values: [Double]) -> Double { values.reduce(0, +) / Double(values.count) }

    /// The one day without which the rest would be on the plan, give or take what the burn estimate is.
    func dayThatTippedIt(_ days: [Date], giveOrTake: Double) -> Date? {
        guard let whole = stretch(days), let planned = whole.planned, whole.counted > Self.enough,
              abs(whole.gap - planned) > giveOrTake else { return nil }
        let candidates = days.filter { food.day($0).counts }.compactMap { day -> (day: Date, off: Double)? in
            guard let rest = stretch(days.filter { $0 != day }), let planned = rest.planned else { return nil }
            return (day, abs(rest.gap - planned))
        }
        guard let best = candidates.min(by: { $0.off < $1.off }), best.off <= giveOrTake else { return nil }
        return best.day
    }
}

/// Four weeks in which the food says one thing and the scale another.
struct ScaleDisagreement: Equatable {
    /// A day's gap on average. Over is positive.
    let gap: Double
    /// The trend's change.
    let changeKg: Double
    /// It moved, only the other way.
    let isOpposite: Bool

    static let days = 28

    /// Only once the burn is measured, with most of the days full, and a gap that should have shown.
    init?(log: BalanceLog, history: [ExpenditureEstimate], kcalPerKg: Double) {
        let days = log.lastDays(Self.days)
        guard let first = days.first, let stretch = log.stretch(days),
              Double(stretch.counted) >= ExpenditureEngine.Constants.calibratedLoggedFraction * Double(Self.days),
              kcalPerKg > 0 else { return nil }
        let within = history.filter { $0.day >= first && !$0.isProvisional && $0.trendWeightKg != nil }
        guard let start = within.first, let last = within.last, let startKg = start.trendWeightKg, let lastKg = last.trendWeightKg,
              log.calendar.dateComponents([.day], from: first, to: start.day).day ?? Self.days <= 2 else { return nil }
        let expectedKg = stretch.gap * Double(Self.days) / kcalPerKg
        guard RealChange.isRealWeight(firstKg: startKg, lastKg: startKg + expectedKg) else { return nil }
        let changeKg = lastKg - startKg
        let didMove = RealChange.isRealWeight(firstKg: startKg, lastKg: lastKg)
        guard !didMove || (changeKg > 0) != (expectedKg > 0) else { return nil }
        gap = stretch.gap
        self.changeKg = changeKg
        isOpposite = didMove
    }
}
