//
//  Habit.swift
//  Compound
//

import Foundation

/// The three things worth doing often.
enum Habit: String, CaseIterable, Identifiable {
    case weighedIn, trained, loggedFood

    var id: String { rawValue }

    var name: String {
        switch self {
        case .weighedIn: return String(localized: "Weigh-Ins")
        case .trained: return String(localized: "Workouts")
        case .loggedFood: return String(localized: "Food")
        }
    }

    var symbol: String {
        switch self {
        case .weighedIn: return Symbol.scaleWeight
        case .trained: return Symbol.workout
        case .loggedFood: return Symbol.meal
        }
    }

    /// How many days of a week are enough, for the two the expenditure estimate reads. It starts to be
    /// trusted at 14 weigh-ins in 21 days and 80% of days logged in full, and a week's share of that is this.
    /// Compound's own choice (`MethodInfo.habitLine`).
    static let enoughWeighIns = share(Double(ExpenditureEngine.Constants.minWeighIns) / Double(ExpenditureEngine.Constants.minDays))
    static let enoughFood = share(ExpenditureEngine.Constants.calibratedLoggedFraction)

    private static func share(_ fraction: Double) -> Int { Int((fraction * 7).rounded(.up)) }
}

/// One week of a habit: a tube of seven, filled from the bottom.
struct HabitWeek: Identifiable, Equatable {
    /// Its first day.
    let id: Date
    let days: [Date]
    /// For each of its days. Two workouts in a day are two; two weigh-ins are one.
    let counts: [Int]
    let enough: Int
    var isNow = false
    /// A break from logging runs through it.
    var isAway = false
    /// How many of its workouts were ten-minute ones.
    var shorts = 0
    /// It came up short, and a spare week filled the gap.
    var isFilled = false

    static let beads = 7

    var count: Int { counts.reduce(0, +) }
    var isEnough: Bool { count >= enough }
    var isEmpty: Bool { count == 0 }

    func isKept(_ day: Date) -> Bool {
        days.firstIndex(of: day).map { counts[$0] > 0 } ?? false
    }
}

/// Every day each habit was kept.
struct HabitLog {
    private let counts: [Habit: [Date: Int]]
    private let shorts: [Date: Int]
    private let filledWeeks: Set<Date>
    private let food: FoodDays
    private let calendar: Calendar
    private let now: Date
    let workoutGoal: Int

    init(
        sessions: [WorkoutSessionModel],
        measurements: [BodyMeasurementEntry],
        food: FoodDays,
        workoutGoal: Int,
        filledWeeks: [Date] = [],
        now: Date,
        calendar: Calendar
    ) {
        let today = calendar.startOfDay(for: now)
        // The day a workout started is the day it belongs to, as the weekly goal has it.
        let finished = sessions.filter { $0.isFinishedWorkout && $0.dateCreated <= now }
        let workouts = finished.map { calendar.startOfDay(for: $0.dateCreated) }
        shorts = Dictionary(
            finished.filter { $0.isShort == true }.map { (calendar.startOfDay(for: $0.dateCreated), 1) }, uniquingKeysWith: +
        )
        self.filledWeeks = Set(filledWeeks)
        let weighIns = Set(measurements.filter { $0.deletedAt == nil && $0.weightKg != nil }.map { calendar.startOfDay(for: $0.date) })
        var meals: [Date: Int] = [:]
        var day = food.first ?? today.addingTimeInterval(1)
        while day <= today {
            if food.day(day).counts { meals[day] = 1 }
            day = calendar.date(byAdding: .day, value: 1, to: day) ?? .distantFuture
        }
        counts = [
            .trained: Dictionary(workouts.map { ($0, 1) }, uniquingKeysWith: +),
            .weighedIn: Dictionary(uniqueKeysWithValues: weighIns.filter { $0 <= today }.map { ($0, 1) }),
            .loggedFood: meals
        ]
        self.food = food
        self.calendar = calendar
        self.now = now
        self.workoutGoal = workoutGoal
    }

    func enough(_ habit: Habit) -> Int {
        switch habit {
        case .weighedIn: return Habit.enoughWeighIns
        case .trained: return workoutGoal
        case .loggedFood: return Habit.enoughFood
        }
    }

    /// The first day of the first one kept.
    func first(_ habit: Habit) -> Date? { counts[habit]?.keys.min() }

    func weekStart(_ date: Date) -> Date {
        calendar.dateInterval(of: .weekOfYear, for: date)?.start ?? calendar.startOfDay(for: date)
    }

    func week(_ habit: Habit, containing date: Date) -> HabitWeek {
        let start = weekStart(date)
        let days = (0..<7).compactMap { calendar.date(byAdding: .day, value: $0, to: start) }
        return HabitWeek(
            id: start,
            days: days,
            counts: days.map { counts[habit]?[$0] ?? 0 },
            enough: enough(habit),
            isNow: start == weekStart(now),
            isAway: habit == .loggedFood && days.contains(where: food.isInBreak),
            shorts: habit == .trained ? days.reduce(0) { $0 + (shorts[$1] ?? 0) } : 0,
            isFilled: habit == .trained && filledWeeks.contains(start)
        )
    }

    /// `count` weeks in a row, the last of them the one with `date` in it.
    func weeks(_ habit: Habit, endingWith date: Date, count: Int) -> [HabitWeek] {
        (0..<count).reversed().compactMap { back in
            calendar.date(byAdding: .weekOfYear, value: -back, to: date).map { week(habit, containing: $0) }
        }
    }

    /// The weeks that began in a year, from the first with anything in it to now.
    func weeks(_ habit: Habit, inYear year: Int) -> [HabitWeek] {
        guard let first = first(habit) else { return [] }
        var weeks: [HabitWeek] = []
        var start = weekStart(first)
        if let newYear = calendar.date(from: DateComponents(year: year, month: 1, day: 1)), newYear > start {
            start = weekStart(newYear)
            if start < newYear { start = calendar.date(byAdding: .weekOfYear, value: 1, to: start) ?? .distantFuture }
        }
        while start <= now, calendar.component(.year, from: start) == year {
            weeks.append(week(habit, containing: start))
            start = calendar.date(byAdding: .weekOfYear, value: 1, to: start) ?? .distantFuture
        }
        return weeks
    }

    func foodDay(_ day: Date) -> FoodDays.Day { food.day(day) }
    func isInBreak(_ day: Date) -> Bool { food.isInBreak(day) }
}
