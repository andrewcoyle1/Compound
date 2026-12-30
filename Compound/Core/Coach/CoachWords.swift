//
//  CoachWords.swift
//  Compound
//
//  What the coach's status line and drawings say. The server sends kinds and raw numbers; the
//  words and the number formats are the app's.
//

import Foundation

enum CoachWords {

    /// What it is doing while it runs `tool`.
    static func reading(_ tool: String?) -> String {
        tool.flatMap { readings[$0] }.map { String(localized: $0) } ?? String(localized: "Thinking…")
    }

    private static let readings: [String: LocalizedStringResource] = [
        "get_profile_and_targets": "Checking your profile and targets…",
        "get_workout_history": "Reading your workouts…",
        "get_exercise_progress": "Checking your exercise progress…",
        "get_training_volume": "Checking your training volume…",
        "get_nutrition": "Checking your nutrition…",
        "get_body_metrics": "Reading your body metrics…",
        "get_expenditure": "Checking your expenditure…",
        "get_steps": "Counting your steps…",
        "get_plan": "Reading your plan…",
        "get_check_ins": "Reading your check-ins…",
        "show_block": "Adding a card…"
    ]

    /// A figure with its unit. Weights come in the unit named.
    static func figure(_ value: Double?, unit: CoachDrawing.Unit, locale: Locale = .autoupdatingCurrent) -> String {
        guard let value else { return Format.placeholder }
        func number(_ digits: Int) -> String {
            value.formatted(.number.precision(.fractionLength(0...digits)).locale(locale))
        }
        switch unit {
        case .kilograms, .pounds: return "\(number(1)) \(unit.rawValue)"
        case .kilogramsPerWeek: return String(localized: "\("\(number(2)) kg") a week")
        case .poundsPerWeek: return String(localized: "\("\(number(2)) lb") a week")
        case .kcal: return Format.kcal(value, locale: locale)
        case .grams: return Format.grams(value, locale: locale)
        case .steps: return "\(number(0)) \(String(localized: "steps"))"
        }
    }

    /// "1,640 / 2,200 kcal".
    static func progress(of row: CoachDrawing.TargetRow, locale: Locale = .autoupdatingCurrent) -> String {
        func number(_ value: Double) -> String {
            value.formatted(.number.precision(.fractionLength(0)).locale(locale))
        }
        let eaten = row.value.map(number) ?? Format.placeholder
        guard let target = row.target else { return "\(eaten) \(row.unit.rawValue)" }
        return "\(eaten) / \(number(target)) \(row.unit.rawValue)"
    }
}

extension CoachDrawing.Trend {
    var title: String {
        switch metric {
        case .weight: return String(localized: "Weight")
        case .expenditure: return String(localized: "Expenditure")
        case .steps: return String(localized: "Steps")
        case .exerciseOneRepMax:
            return exerciseName.map { String(localized: "\($0) Estimated 1RM") } ?? String(localized: "Estimated 1RM")
        }
    }

    /// The smoothed line where there is one, else the readings.
    var line: [CoachDrawing.Point] { trend ?? points }
}

extension CoachDrawing.Nutrient {
    var title: String {
        switch self {
        case .calories: return String(localized: "Calories")
        case .protein: return String(localized: "Protein")
        case .carbs: return String(localized: "Carbs")
        case .fat: return String(localized: "Fat")
        }
    }
}

extension CoachDrawing.Stat {
    var title: String {
        switch key {
        case .weightTrend: return String(localized: "Trend Weight")
        case .weightRatePerWeek: return String(localized: "Weekly Change")
        case .goalWeight: return String(localized: "Goal Weight")
        case .expenditure: return String(localized: "Expenditure")
        case .calorieTarget: return String(localized: "Calorie Target")
        case .proteinTarget: return String(localized: "Protein Target")
        case .todayCalories: return String(localized: "Calories Today")
        case .todayProtein: return String(localized: "Protein Today")
        case .stepsAverage: return String(localized: "Average Steps")
        case .exerciseOneRepMax:
            return exerciseName.map { String(localized: "\($0) 1RM") } ?? String(localized: "Estimated 1RM")
        }
    }
}

extension CoachDrawing.Action {
    var title: String {
        switch self {
        case .logWeight: return String(localized: "Log Weight")
        case .logMeal: return String(localized: "Log Meal")
        case .startWorkout: return String(localized: "Start Workout")
        case .openCheckIn: return String(localized: "Open Check-In")
        case .openDietPlan: return String(localized: "Open Diet Plan")
        case .openExercise(_, let name):
            return name.map { String(localized: "View \($0)") } ?? String(localized: "View Exercise")
        case .openMetric(.weight): return String(localized: "View Weight Trend")
        case .openMetric(.expenditure): return String(localized: "View Expenditure")
        case .openMetric(.steps): return String(localized: "View Steps")
        }
    }
}
