//
//  TipRules.swift
//  Compound
//
//  When each tip helps, worked out from what is saved.
//

import Foundation

enum TipRules {
    static let firstDays = 7

    /// An account with no date is taken for a new one.
    static func isPastFirstWeek(joined: Date?, now: Date, calendar: Calendar = .current) -> Bool {
        guard let joined, let week = calendar.date(byAdding: .day, value: firstDays, to: joined) else { return false }
        return now >= week
    }

    /// The day after a workout was skipped, for somebody who never made one lighter. An easy round and the training plan
    /// make a workout lighter by themselves, so only what they asked for counts as having used it.
    static func isLighterDayDue(skips: [CycleSkip], hasAskedForLighter: Bool, now: Date, calendar: Calendar = .current) -> Bool {
        guard !hasAskedForLighter, let yesterday = calendar.date(byAdding: .day, value: -1, to: now) else { return false }
        return skips.contains { calendar.isDate($0.date, inSameDayAs: yesterday) }
    }

    /// How often they have had a meal of today, this time included, once that is as often as the widget needs to offer it.
    static func timesForHomeScreenLog(
        meal: MealLogModel, meals: [MealLogModel], hasWidget: Bool, now: Date, calendar: Calendar = .current
    ) -> Int? {
        guard !hasWidget, calendar.isDate(meal.date, inSameDayAs: now), !meal.isHealthKitImport else { return nil }
        let foods = Set(meal.items.map(\.foodKey))
        let before = Tray.usualMeals(meals, name: MealName(at: meal.date, calendar: calendar), before: now, calendar: calendar)
        guard let usual = before.first(where: { Set($0.items.map(\.foodKey)) == foods }) else { return nil }
        return usual.times + 1 >= DaySnapshot.fewestTimes ? usual.times + 1 : nil
    }

    /// With a follower, for somebody who never kept a workout to themselves.
    static func isPrivateWorkoutDue(hasFollower: Bool, sessions: [WorkoutSessionModel]) -> Bool {
        hasFollower && !sessions.contains { $0.isKeptPrivate == true }
    }
}
