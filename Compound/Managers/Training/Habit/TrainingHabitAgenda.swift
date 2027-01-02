//
//  TrainingHabitAgenda.swift
//  Compound
//

import Foundation

/// Which days a habit is waiting on, worked out from the last finished workout. Pure: the workouts, the goal
/// and the time are passed in.
///
/// A day is missed when it was picked, it is over, and nothing was done since. Training on a day that wasn't
/// picked counts, and lets go of the earliest day that week no longer needs.
struct TrainingHabitAgenda {

    /// What only this phone remembers.
    struct Memory: Codable, Equatable {
        /// When the days or the moment last changed: nothing before it was missed.
        var changedOn: Date?
        /// The day whose workout was moved to the day after.
        var movedOn: Date?
    }

    let habit: TrainingHabit
    let goal: Int
    private let sessionsPerDay: [Date: Int]
    private let memory: Memory
    private let calendar: Calendar
    private let now: Date
    private let today: Date
    /// The first day that can be waited on: after the last workout, or from when the days were picked.
    private let anchor: Date

    /// `workouts` are the starts of finished workouts.
    init(
        habit: TrainingHabit, goal: Int, workouts: [Date], memory: Memory = Memory(), now: Date, calendar: Calendar = .current
    ) {
        self.habit = habit
        self.goal = goal
        self.memory = memory
        self.calendar = calendar
        self.now = now
        let today = calendar.startOfDay(for: now)
        self.today = today
        let past = workouts.filter { $0 <= now }
        // Nothing before the week of the last workout is ever asked about, and the log only grows.
        let from = past.max().map { calendar.weekRange(of: $0).lowerBound } ?? today
        let days = past.filter { $0 >= from }.map { calendar.startOfDay(for: $0) }
        sessionsPerDay = Dictionary(days.map { ($0, 1) }, uniquingKeysWith: +)
        let changed = memory.changedOn.map { calendar.startOfDay(for: $0) }
        if let last = days.max() {
            let next = calendar.date(byAdding: .day, value: 1, to: last) ?? last
            anchor = max(next, changed ?? .distantPast)
        } else {
            anchor = changed ?? today
        }
    }

    var hasTrainedToday: Bool { sessionsPerDay[today] != nil }

    /// Picked days gone by with nothing done since the last workout.
    var missed: Int { waited(through: today).count { $0 < today } }

    /// Today is one of the days, and its workout is still to do.
    var isToday: Bool { waited(through: today).contains(today) }

    /// Today's workout was put off until tomorrow.
    var isMovedToday: Bool { memory.movedOn.map { calendar.startOfDay(for: $0) } == today }

    /// Something was missed since the last workout, and it wasn't put off today.
    var isLate: Bool { missed > 0 && !isMovedToday }

    /// A workout is waited for today, whatever the plan's rest days say: the day says when, the plan only what.
    var waitsToday: Bool { isToday || isLate }

    /// So many in a row that the moment itself may be wrong.
    var asksAboutTime: Bool { missed >= Self.missesToAsk && missed < Self.missesToStopAsking }

    /// Compound's own choices.
    static let missesToAsk = 2
    private static let missesToStopAsking = 15

    /// The next day it waits on, today included.
    var nextDay: Date? {
        waited(through: day(today, plus: 14)).first { $0 >= today }
    }

    // MARK: - The days

    private func day(_ day: Date, plus days: Int) -> Date { calendar.date(byAdding: .day, value: days, to: day) ?? day }

    private func isPicked(_ date: Date) -> Bool {
        if let moved = memory.movedOn.map({ calendar.startOfDay(for: $0) }) {
            if date == moved { return false }
            if date == day(moved, plus: 1) { return true }
        }
        // Sunday is 1 in Calendar, and 7 here.
        return habit.days.contains((calendar.component(.weekday, from: date) + 5) % 7 + 1)
    }

    private func week(of day: Date) -> DateInterval {
        calendar.dateInterval(of: .weekOfYear, for: day) ?? DateInterval(start: day, duration: 7 * 86_400)
    }

    private func sessions(inWeekOf day: Date) -> Int {
        let week = week(of: day)
        return sessionsPerDay.reduce(0) { $0 + ($1.key >= week.start && $1.key < week.end ? $1.value : 0) }
    }

    /// Workouts the week of `day` still needs.
    func owed(inWeekOf day: Date) -> Int { max(0, goal - sessions(inWeekOf: day)) }

    /// The picked days from the first that counts through `last`, without those the week no longer needs.
    private func waited(through last: Date) -> [Date] {
        let firstWeek = week(of: anchor)
        let inFirstWeek = pickedDays(from: anchor, before: firstWeek.end)
        let kept = inFirstWeek.suffix(owed(inWeekOf: anchor))
        return (kept + pickedDays(from: firstWeek.end, before: day(last, plus: 1))).filter { $0 <= last }
    }

    private func pickedDays(from first: Date, before end: Date) -> [Date] {
        var days: [Date] = []
        var date = first
        while date < end {
            if isPicked(date) { days.append(date) }
            let next = day(date, plus: 1)
            guard next > date else { break }
            date = next
        }
        return days
    }

    // MARK: - Reminders

    enum ReminderReason: Equatable {
        /// A day that was picked.
        case picked
        /// Something was missed since the last workout.
        case stillNext
        /// The same, and one more makes the week.
        case lastOfWeek
    }

    struct Reminder: Equatable {
        let date: Date
        let reason: ReminderReason
    }

    /// After this many with no workout, it says nothing more. Compound's own choice.
    static let mostUnanswered = 3
    private static let daysAhead = 21

    /// The times to ask at, from now: one on each day waited on, and one the day after the first that gets away.
    var reminders: [Reminder] {
        guard habit.reminds else { return [] }
        var days: [Date] = []
        for waited in waited(through: day(max(today, anchor), plus: Self.daysAhead)) {
            days.append(waited)
            let next = day(waited, plus: 1)
            if !isPicked(next) { days.append(next) }
        }
        return days.prefix(Self.mostUnanswered).enumerated().compactMap { place, day in
            let date = TrainingHabit.date(habit.minutes, on: day, calendar: calendar)
            guard date > now else { return nil }
            return Reminder(date: date, reason: place == 0 ? .picked : owed(inWeekOf: day) == 1 ? .lastOfWeek : .stillNext)
        }
    }
}
