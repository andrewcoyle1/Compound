//
//  DayWeeks.swift
//  Compound
//
//  The weeks the Nutrition tab's day rings turn through. A page is seven days, and the one it opens on
//  ends today, so the days just gone are always all there.
//

import Foundation

enum DayWeeks {
    /// How far the strip goes by itself, in weeks. The calendar reaches any day.
    static let before = 52
    static let after = 2

    /// The pages to turn through: page 0 ends today. Wide enough for the day being looked at.
    static func pages(showing day: Date, today: Date, calendar: Calendar = .current) -> ClosedRange<Int> {
        let page = page(of: day, today: today, calendar: calendar)
        return min(page, -before)...max(page, after)
    }

    static func page(of day: Date, today: Date, calendar: Calendar = .current) -> Int {
        let days = calendar.dateComponents(
            [.day],
            from: calendar.startOfDay(for: today),
            to: calendar.startOfDay(for: day)
        ).day ?? 0
        return Int((Double(days) / 7).rounded(.up))
    }

    /// A page's seven days, each at its start, oldest first.
    static func days(onPage page: Int, today: Date, calendar: Calendar = .current) -> [Date] {
        let start = calendar.startOfDay(for: today)
        return (-6...0).compactMap { calendar.date(byAdding: .day, value: 7 * page + $0, to: start) }
    }
}
