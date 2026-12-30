//
//  HabitLog+Late.swift
//  Compound
//

import Foundation

extension HabitLog {
    /// A day of the week that keeps getting away.
    struct LateDay: Equatable {
        /// 1 for Sunday.
        let weekday: Int
        let kept: Int
        let weeks: Int
    }

    static let weeksRead = 8
    /// Kept twice in eight at most, and three times less than any other day. Compound's own choice.
    static let mostKept = 2
    static let gap = 3

    /// The one day of food that keeps getting away, over eight full weeks. Nil when none stands out.
    func lateDay(_ habit: Habit, now: Date, calendar: Calendar) -> LateDay? {
        guard let first = first(habit), let lastWeek = calendar.date(byAdding: .weekOfYear, value: -1, to: now) else { return nil }
        let weeks = weeks(habit, endingWith: lastWeek, count: Self.weeksRead)
        guard let start = weeks.first?.id, first < (calendar.date(byAdding: .day, value: 7, to: start) ?? start) else { return nil }
        let kept = (0..<7).map { place in weeks.count { $0.counts[place] > 0 } }
        let sorted = kept.sorted()
        guard sorted[0] <= Self.mostKept, sorted[1] - sorted[0] >= Self.gap,
              let place = kept.firstIndex(of: sorted[0]), let day = weeks.first?.days[place] else { return nil }
        return LateDay(weekday: calendar.component(.weekday, from: day), kept: sorted[0], weeks: Self.weeksRead)
    }
}
