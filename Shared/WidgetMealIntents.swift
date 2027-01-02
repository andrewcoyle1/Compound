//
//  WidgetMealIntents.swift
//  Compound
//
//  The What's Next widget's two buttons that log without opening the app. A `LiveActivityIntent` runs in the
//  app's process, launched in the background if need be, which is the only place a meal can be saved from.
//

import AppIntents
import Foundation

@MainActor
protocol WidgetMealHandling {
    func logUsualMeal(id: String, for time: DaySnapshot.MealTime) async
    func undoWidgetMeal(id: String) async
}

/// Set by `AppDelegate` before any `perform()`. Nil in the widget's own process.
@MainActor
enum WidgetMealHandler {
    static var current: (any WidgetMealHandling)?
}

struct LogUsualMealIntent: LiveActivityIntent {
    static let title: LocalizedStringResource = "Log a Usual Meal"
    /// Only for the widget: it needs a meal the widget showed.
    static let isDiscoverable = false

    @Parameter(title: "Meal")
    var mealId: String

    @Parameter(title: "Time")
    var time: String

    init() {
        mealId = ""
        time = ""
    }

    init(mealId: String, time: DaySnapshot.MealTime) {
        self.mealId = mealId
        self.time = time.rawValue
    }

    @MainActor
    func perform() async throws -> some IntentResult {
        if let time = DaySnapshot.MealTime(rawValue: time) {
            await WidgetMealHandler.current?.logUsualMeal(id: mealId, for: time)
        }
        return .result()
    }
}

struct UndoWidgetMealIntent: LiveActivityIntent {
    static let title: LocalizedStringResource = "Undo a Logged Meal"
    static let isDiscoverable = false

    @Parameter(title: "Meal")
    var mealId: String

    init() {
        mealId = ""
    }

    init(mealId: String) {
        self.mealId = mealId
    }

    @MainActor
    func perform() async throws -> some IntentResult {
        await WidgetMealHandler.current?.undoWidgetMeal(id: mealId)
        return .result()
    }
}
