//
//  HabitDays.swift
//  Compound
//

import Foundation

/// A habit is kept or not kept on a day, so it is counted in days: two weigh-ins on one morning are
/// one day of weighing in.
enum HabitDays {

    /// The days of the week holding `now` with at least one of `dates`.
    static func countThisWeek(_ dates: [Date], now: Date, calendar: Calendar) -> Int {
        guard let week = calendar.dateInterval(of: .weekOfYear, for: now) else { return 0 }
        return Set(dates.filter { $0 >= week.start && $0 < week.end }.map { calendar.startOfDay(for: $0) }).count
    }
}
