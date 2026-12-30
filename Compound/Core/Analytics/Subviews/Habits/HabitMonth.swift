//
//  HabitMonth.swift
//  Compound
//

import Foundation

/// One month as a calendar draws it.
struct HabitMonth: Equatable {
    /// Midnight on the first.
    let start: Date
    /// Empty places before the first, so that it falls under its own weekday.
    let leading: Int
    let days: [Date]
    /// How many of its days have come, today included.
    let elapsed: Int

    init(containing date: Date, now: Date, calendar: Calendar) {
        let interval = calendar.dateInterval(of: .month, for: date)
        let first = interval?.start ?? calendar.startOfDay(for: date)
        let count = calendar.range(of: .day, in: .month, for: first)?.count ?? 0
        start = first
        leading = (calendar.component(.weekday, from: first) - calendar.firstWeekday + 7) % 7
        days = (0..<count).compactMap { calendar.date(byAdding: .day, value: $0, to: first) }
        elapsed = days.count { $0 <= now }
    }
}
