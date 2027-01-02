//
//  ProgressLibraryWords.swift
//  Compound
//
//  Everything You Track's figures and findings in words.
//

import Foundation

extension ProgressRow {
    private static func count(_ value: Double) -> String {
        value.formatted(.number.precision(.fractionLength(0...1)))
    }

    /// "-3.1 kg", or that there is none. Nil when it has nothing to compare with.
    func changeText(_ figures: ProgressFigures) -> String? {
        switch change {
        case .real(let amount), .plain(let amount):
            guard let unit else {
                return amount.formatted(.number.precision(.fractionLength(0...1)).sign(strategy: .always(includingZero: false)))
            }
            return figures.changeWithUnit(amount, unit)
        case .level: return String(localized: "progress.level", defaultValue: "Level")
        case .same: return String(localized: "No change")
        case .none, .lacksMax: return nil
        }
    }

    /// "82.4 kg", "7,963", "3.6": without what it is counted by.
    func figureText(_ figures: ProgressFigures) -> String {
        guard let figure else { return Format.placeholder }
        return unit.map { figures.withUnit(figure, $0) } ?? Self.count(figure)
    }

    /// "a day", "a week", for a figure that is counted by one.
    var rateText: String? {
        switch subject {
        case .habit(.trained): return String(localized: "a week")
        case .habit: return String(localized: "days a week")
        case .metric(let metric): return metric.isDailyMean || metric == .expenditure ? String(localized: "a day") : nil
        }
    }

    /// "82.4 kg", "7,963 a day", "3.6 a week".
    func standingText(_ figures: ProgressFigures) -> String {
        guard figure != nil else { return Format.placeholder }
        let text = figureText(figures)
        switch subject {
        case .habit(.trained): return String(localized: "\(text) a week")
        case .habit: return String(localized: "\(text) days a week")
        case .metric: return rateText == nil ? text : String(localized: "\(text) a day")
        }
    }

    /// "1 more weigh-in", for one that needs it.
    var waitingText: String? {
        if change == .lacksMax { return ProgressSeries.lacksMaxText }
        guard case .none(let more?) = change, case .metric(let metric) = subject else { return nil }
        switch metric {
        case .weight: return String(localized: "\(more) more weigh-ins")
        case .lift: return String(localized: "\(more) more workouts")
        default: return String(localized: "\(more) more readings")
        }
    }
}

extension ProgressSeries {
    /// In place of how many more workouts it needs, as more of the same would never give it one.
    static var lacksMaxText: String { String(localized: "Sets too long for a max") }
}

extension ProgressFinding {
    private static func date(_ date: Date) -> String { date.formatted(.dateTime.month(.wide).day()) }

    func title(_ figures: ProgressFigures) -> String {
        switch self {
        case .moved(let series):
            let change = series.change ?? 0
            let since = Self.date(series.points.first?.date ?? .now)
            guard series.metric == .expenditure else {
                return String(localized: "\(series.name): \(figures.changeWithUnit(change, series.unit)) since \(since)")
            }
            let amount = figures.withUnit(abs(change), series.unit)
            return change < 0
                ? String(localized: "You burn \(amount) a day less than on \(since)")
                : String(localized: "You burn \(amount) a day more than on \(since)")
        case .best(let series, let record):
            return String(localized: "\(series.name) reached its best: \(figures.withUnit(record.best.value, series.unit))")
        case .shortMuscles(let muscles): return String(localized: "\(muscles.count) muscles are under 10 sets")
        case .protein(let week): return String(localized: "Protein reached on \(week.reached) of \(week.logged) days")
        }
    }

    /// `isBig` has room for more.
    func detail(_ figures: ProgressFigures, isBig: Bool) -> String {
        switch self {
        case .moved: return String(localized: "More than its give or take, so it's a real change.")
        case .best(let series, let record):
            let day = Self.date(record.best.date)
            guard isBig else { return String(localized: "on \(day)") }
            let before = figures.withUnit(record.before.value, series.unit)
            return series.unit == .reps
                ? String(localized: "On \(day). Your best before was \(before).")
                : String(localized: "One rep, estimated, on \(day). Your best before was \(before).")
        case .shortMuscles(let muscles):
            guard isBig else { return String(localized: "in the last 7 days") }
            return muscles.map(\.name).formatted(.list(type: .and))
        case .protein(let week):
            let target = String(localized: "\(figures.withUnit(week.target, .grams)) is your target.")
            let missing = week.days.count - week.logged
            guard missing > 0 else { return target }
            return "\(target) \(String(localized: "\(missing) days aren't logged in full."))"
        }
    }
}

extension ProgressLibrary.Looked {
    var name: String {
        switch self {
        case .lifts: return String(localized: "looked.lifts", defaultValue: "your lifts")
        case .muscles: return String(localized: "looked.muscles", defaultValue: "the sets each muscle got")
        case .protein: return String(localized: "looked.protein", defaultValue: "your protein")
        case .expenditure: return String(localized: "looked.expenditure", defaultValue: "what you burn")
        case .tape: return String(localized: "looked.tape", defaultValue: "your measurements")
        case .steps: return String(localized: "looked.steps", defaultValue: "your steps")
        }
    }
}

extension ProgressLibrary.Group {
    var title: String {
        switch self {
        case .body: return String(localized: "Body")
        case .training: return String(localized: "Training")
        case .food: return String(localized: "Food")
        case .habits: return String(localized: "Habits")
        }
    }

    /// The screen its title opens.
    var main: ProgressOverview {
        switch self {
        case .body: return .body
        case .training: return .workouts
        case .food: return .nutrition
        case .habits: return .habits
        }
    }

    /// The other screens that show several of its figures at once.
    var others: [ProgressOverview] {
        switch self {
        case .body: return [.goal, .photos]
        case .training: return [.muscles, .exercises]
        case .food: return [.energy]
        case .habits: return [.thisWeek, .weeks]
        }
    }

    /// What starts it, while there is nothing in it. What starts the others starts the habits.
    var starter: ProgressTab.Starter? {
        switch self {
        case .body: return .weighIn
        case .training: return .train
        case .food: return .food
        case .habits: return nil
        }
    }
}

/// The screens that show several figures at once.
enum ProgressOverview: String, CaseIterable, Identifiable {
    case thisWeek, weeks, goal, energy, workouts, muscles, exercises, nutrition, body, photos, habits
    var id: String { rawValue }

    var title: String {
        switch self {
        case .thisWeek: return String(localized: "This Week")
        case .weeks: return String(localized: "Weekly Review")
        case .goal: return String(localized: "Goal Progress")
        case .energy: return String(localized: "Energy Balance")
        case .workouts: return String(localized: "Workouts")
        case .muscles: return String(localized: "Muscle Groups")
        case .exercises: return String(localized: "Exercises")
        case .nutrition: return String(localized: "Nutrition")
        case .body: return String(localized: "Body Metrics")
        case .photos: return String(localized: "Progress Photos")
        case .habits: return String(localized: "Habits")
        }
    }

    var symbol: String {
        switch self {
        case .thisWeek: return Symbol.calendar
        case .weeks: return Symbol.week
        case .goal: return Symbol.goal
        case .energy: return Symbol.expenditure
        case .workouts: return Symbol.workout
        case .muscles: return Symbol.muscleGroup
        case .exercises: return Symbol.exercise
        case .nutrition: return Symbol.nutrition
        case .body: return Symbol.measurement
        case .photos: return Symbol.camera
        case .habits: return Symbol.habits
        }
    }
}
