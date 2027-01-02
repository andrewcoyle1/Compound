//
//  WeekStory.swift
//  Compound
//
//  Seven days as a short story: what was trained, eaten and weighed, side by side, and next week's target.
//  A pure function of the logs, so every line of it is tested without a manager.
//

import Foundation

struct WeekStory: Equatable {

    enum Chapter: String, CaseIterable, Identifiable {
        case trained, eaten, weight, together, target

        var id: String { rawValue }

        var title: String {
            switch self {
            case .trained: return String(localized: "Trained")
            case .eaten: return String(localized: "Eaten")
            case .weight: return String(localized: "Weight")
            case .together: return String(localized: "Together")
            case .target: return String(localized: "Target")
            }
        }

        var symbol: String {
            switch self {
            case .trained: return Symbol.workout
            case .eaten: return Symbol.meal
            case .weight: return Symbol.scaleWeight
            case .together: return Symbol.week
            case .target: return Symbol.goal
            }
        }
    }

    struct Day: Identifiable, Equatable {
        let dayKey: String
        let date: Date
        /// Working sets completed.
        let sets: Int
        let hasTrained: Bool
        /// Nil when nothing was logged.
        let intakeKcal: Double?
        let proteinGrams: Double
        /// Nil with no diet plan.
        let target: DailyMacroTarget?

        var id: String { dayKey }
        var isLogged: Bool { intakeKcal != nil }

        /// Compound's own choice, not a finding: nine tenths of the target counts as reaching it.
        static let proteinShare = 0.9

        var hasEnoughProtein: Bool {
            guard isLogged, let target, target.proteinGrams > 0 else { return false }
            return proteinGrams >= target.proteinGrams * Self.proteinShare
        }

        var weekday: String { date.formatted(.dateTime.weekday(.wide)) }
        var letter: String { date.formatted(.dateTime.weekday(.narrow)) }
    }

    let review: WeeklyReview
    /// Oldest first.
    let days: [Day]
    /// The trend at each weigh-in of the last two weeks, in kilograms.
    let trend: [TrendPoint]

    // MARK: - Reading it

    var loggedDays: [Day] { days.filter(\.isLogged) }
    var trainedDays: [Day] { days.filter(\.hasTrained) }
    var enoughProteinDays: Int { days.filter(\.hasEnoughProtein).count }
    var hasProteinTarget: Bool { days.contains { ($0.target?.proteinGrams ?? 0) > 0 } }
    /// Logged, and under the protein target.
    var shortDays: [Day] { hasProteinTarget ? loggedDays.filter { !$0.hasEnoughProtein } : [] }

    /// One workout at most, and no food or weigh-in.
    var isQuiet: Bool { review.sessionCount <= 1 && loggedDays.isEmpty && review.latestWeightKg == nil }

    /// Side by side is only worth a look with days in both columns.
    static let leastLoggedDaysTogether = 3
    var canCompare: Bool { !trainedDays.isEmpty && hasProteinTarget && loggedDays.count >= Self.leastLoggedDaysTogether }

    /// What the two columns show, in a sentence. It says what happened, and claims no cause.
    var comparison: String {
        let short = shortDays
        if short.isEmpty { return String(localized: "You reached your protein on every day you logged.") }
        let trained = short.filter(\.hasTrained).count
        if trained == short.count {
            return short.count == 1
                ? String(localized: "Your short day was a day you trained. Plan dinner for those.")
                : String(localized: "All your short days were days you trained. Plan dinner for those.")
        }
        if trained == 0 { return String(localized: "You reached your protein on the days you trained.") }
        return String(localized: "\(trained) of your \(short.count) short days were days you trained.")
    }

    // MARK: - Build

    struct Logs {
        var sessions: [WorkoutSessionModel] = []
        var measurements: [BodyMeasurementEntry] = []
        var meals: [MealLogModel] = []
        var userId = ""
        var goal = CircleWeek.defaultGoal
        var templates: [String: ExerciseModel] = [:]
        /// The diet plan's days, Monday first.
        var targets: [DailyMacroTarget] = []
    }

    static let trendDays = 14

    /// The week that `date` is in, by `calendar`.
    static func build(_ logs: Logs, week date: Date, calendar: Calendar = .current) -> WeekStory {
        let review = WeeklyReview.build(
            sessions: logs.sessions,
            measurements: logs.measurements,
            meals: logs.meals,
            week: date,
            userId: logs.userId,
            goal: logs.goal,
            templates: logs.templates,
            dailyTargets: logs.targets,
            calendar: calendar
        )
        let sessions = WorkoutSessionHighlights.sessions(of: logs.userId, inWeekOf: date, history: logs.sessions, calendar: calendar)
        let dates = (0..<7).compactMap { calendar.date(byAdding: .day, value: $0, to: review.week.start) }
        let keys = Set(dates.map(\.dayKey))
        let meals = Dictionary(grouping: logs.meals.filter { keys.contains($0.dayKey) }, by: \.dayKey)
        let days = dates.map { day -> Day in
            let trained = sessions.filter { calendar.isDate($0.dateCreated, inSameDayAs: day) }
            let eaten = meals[day.dayKey]
            // The plan is Monday first, as `NutritionPresenter` reads it.
            let index = (calendar.component(.weekday, from: day) + 5) % 7
            return Day(
                dayKey: day.dayKey,
                date: day,
                sets: trained.flatMap(\.exercises).flatMap(\.workingSets).filter { $0.completedAt != nil }.count,
                hasTrained: !trained.isEmpty,
                intakeKcal: eaten.map { $0.reduce(0) { $0 + $1.totalCalories } },
                proteinGrams: (eaten ?? []).reduce(0) { $0 + $1.totalProteinGrams },
                target: index < logs.targets.count ? logs.targets[index] : nil
            )
        }
        let weighIns = logs.measurements
            .filter { $0.deletedAt == nil && $0.date < review.week.end }
            .compactMap { entry in entry.weightKg.map { (date: entry.date, value: $0) } }
            .sorted { $0.date < $1.date }
        let from = calendar.date(byAdding: .day, value: -trendDays, to: review.week.end) ?? review.week.start
        let trend = WeightTrendCalculator.trend(data: weighIns, calendar: calendar)
            .filter { $0.date >= from }
            .map { TrendPoint(date: $0.date, value: $0.value) }
        return WeekStory(review: review, days: days, trend: trend)
    }

    /// A calendar whose weeks are the seven finished days before `today`. Today is half-lived, and going
    /// over it would make every lunch a missed dinner.
    static func finishedDays(before today: Date, calendar: Calendar = .current) -> (calendar: Calendar, week: Date) {
        let yesterday = calendar.date(byAdding: .day, value: -1, to: calendar.startOfDay(for: today)) ?? today
        var shifted = calendar
        // A week that ends yesterday begins on today's weekday.
        shifted.firstWeekday = calendar.component(.weekday, from: today)
        return (shifted, yesterday)
    }

    /// The seven days a check-in goes over: those before the day it was due, however late it is opened (owner,
    /// 1 Jan 2027). One opened before it is due, as the coach can, goes over those before today.
    static func checkInDays(
        weekStart: Date, checkInWeekday: Int, today: Date, calendar: Calendar = .current
    ) -> (calendar: Calendar, week: Date) {
        let due = CheckInSchedule.dueDay(weekStart: weekStart, checkInWeekday: checkInWeekday, calendar: calendar)
        return finishedDays(before: min(due, today), calendar: calendar)
    }
}
