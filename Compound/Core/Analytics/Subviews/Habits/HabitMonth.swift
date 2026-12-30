//
//  HabitMonth.swift
//  Compound
//

import Foundation

/// The three things worth doing often. A habit is kept or not kept on a day, so it is counted in
/// days: two weigh-ins on one morning are one day of weighing in.
enum Habit: String, CaseIterable, Identifiable {
    case trained, weighedIn, loggedFood

    var id: String { rawValue }

    var name: String {
        switch self {
        case .trained: return String(localized: "Trained")
        case .weighedIn: return String(localized: "Weighed In")
        case .loggedFood: return String(localized: "Logged Food")
        }
    }

    /// The days it was kept on, each as its start.
    static func days(
        of habit: Habit,
        sessions: [WorkoutSessionModel],
        measurements: [BodyMeasurementEntry],
        meals: [MealLogModel],
        calendar: Calendar
    ) -> Set<Date> {
        switch habit {
        case .trained:
            return Set(sessions.filter(\.isFinishedWorkout).compactMap(\.endedAt).map(calendar.startOfDay(for:)))
        case .weighedIn:
            return Set(measurements.filter { $0.deletedAt == nil && $0.weightKg != nil }.map { calendar.startOfDay(for: $0.date) })
        case .loggedFood:
            let keys = Set(meals.filter { $0.totalCalories > 0 }.map(\.dayKey))
            return Set(keys.compactMap { Date(dayKey: $0) }.map(calendar.startOfDay(for:)))
        }
    }
}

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

    func count(in kept: Set<Date>) -> Int {
        days.count(where: kept.contains)
    }
}
