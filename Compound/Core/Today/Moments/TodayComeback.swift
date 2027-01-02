//
//  TodayComeback.swift
//  Compound
//
//  A long gap since the last workout. Today then says hello and offers a smaller start, with nothing about
//  what was missed.
//

import Foundation

struct TodayComeback: Equatable {

    struct Day: Identifiable, Equatable {
        /// 0 is the first shown, and the last is today.
        let id: Int
        let hasTrained: Bool
    }

    // Compound's own choices, not findings.

    /// The fewest days off that count: someone who trains once a week is never greeted this way.
    static let leastDaysOff = 10
    static let daysShown = 14

    /// The days between the last workout and today, neither counted.
    let daysOff: Int
    let days: [Day]

    /// Nil before the first workout, and while the last one is recent.
    static func make(workoutTimes: [Date], now: Date, calendar: Calendar = .current) -> TodayComeback? {
        let today = calendar.startOfDay(for: now)
        guard let latest = workoutTimes.filter({ $0 <= now }).max() else { return nil }
        let last = calendar.startOfDay(for: latest)
        guard let since = calendar.dateComponents([.day], from: last, to: today).day,
              since - 1 >= leastDaysOff else { return nil }
        let first = calendar.date(byAdding: .day, value: 1 - daysShown, to: today) ?? today
        let trained = Set(workoutTimes.filter { $0 >= first && $0 <= now }.map { calendar.startOfDay(for: $0) })
        let days = (0..<daysShown).map { index in
            let day = calendar.date(byAdding: .day, value: index - daysShown + 1, to: today) ?? today
            return Day(id: index, hasTrained: trained.contains(calendar.startOfDay(for: day)))
        }
        return TodayComeback(daysOff: since - 1, days: days)
    }
}
