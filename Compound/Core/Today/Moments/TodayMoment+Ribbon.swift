//
//  TodayMoment+Ribbon.swift
//  Compound
//
//  What each moment is called on the ribbon, and to VoiceOver.
//

import Foundation

extension TodayMoment {

    var name: String {
        switch kind {
        case .setUp: return String(localized: "Set up")
        case .checkIn: return String(localized: "Your week")
        case .weighIn: return String(localized: "Weigh-in")
        case .meal(let meal): return MealName(at: meal.date).title
        case .nextMeal(let meal, _): return meal?.title ?? String(localized: "Meal")
        case .workout, .program: return String(localized: "Workout")
        case .cardio(let cardio): return cardio.sport.title
        case .rest: return String(localized: "Rest")
        case .loggingBreak: return String(localized: "Break")
        case .health: return String(localized: "Health")
        case .steps: return String(localized: "Steps")
        }
    }

    var symbol: String {
        switch kind {
        case .setUp: return Symbol.equipment
        case .checkIn: return Symbol.week
        case .weighIn: return Symbol.scaleWeight
        case .meal, .nextMeal: return Symbol.meal
        case .workout, .program: return Symbol.workout
        case .cardio(let cardio): return cardio.sport.symbol
        case .rest: return Symbol.restDay
        case .loggingBreak: return Symbol.pause
        case .health: return Symbol.health
        case .steps: return Symbol.steps
        }
    }

    /// Its time, "~5:30" for one that is a guess, or its name when it has none.
    func caption(locale: Locale = .autoupdatingCurrent) -> String {
        guard let time else { return name }
        let clock = Self.clock(time, locale: locale)
        return isDone ? clock : "~\(clock)"
    }

    /// Before this hour a 12-hour clock keeps its AM: "1:37" between midnight and breakfast reads as the afternoon.
    private static let nightUntilHour = 4

    /// The time as the locale writes it, less its AM or PM by day. Asking the format itself to omit them makes iOS 26 write "05:30" in US English.
    private static func clock(_ time: Date, locale: Locale) -> String {
        let isNight = Calendar.current.component(.hour, from: time) < nightUntilHour
        let whole = time.formatted(.dateTime.hour().minute().locale(locale).attributedStyle)
        return whole.runs
            .filter { isNight || $0.dateField != .amPM }
            .map { String(whole[$0.range].characters) }
            .joined()
            .trimmingCharacters(in: .whitespaces)
    }

    var spoken: String {
        guard let time else { return name }
        let clock = time.formatted(date: .omitted, time: .shortened)
        return isDone
            ? "\(name), \(clock)"
            : "\(name), \(String(localized: "around \(clock), as last week"))"
    }

    var stop: RibbonStop {
        RibbonStop(id: id, symbol: symbol, caption: caption(), spoken: spoken, isDone: isDone, fraction: kind == .steps ? fraction : 0)
    }
}
