//
//  MealReminder.swift
//  Compound
//
//  Breakfast, lunch and dinner, asked for a day at a time, so that a meal already logged and the day that
//  isn't for logging food are left out.
//

import Foundation

enum MealReminder: CaseIterable {
    case breakfast, lunch, dinner

    /// As long as they last without the app being opened.
    static let daysAhead = 7
    static let ids = (0..<daysAhead * allCases.count).map { "meal_reminder_\($0)" }

    private var title: String {
        switch self {
        case .breakfast: String(localized: "Breakfast")
        case .lunch: String(localized: "Lunch")
        case .dinner: String(localized: "Dinner")
        }
    }

    private var body: String {
        switch self {
        case .breakfast: String(localized: "A reminder to log your breakfast.")
        case .lunch: String(localized: "A reminder to log your lunch.")
        case .dinner: String(localized: "A reminder to log your dinner.")
        }
    }

    /// After midnight.
    private var minutes: Int {
        switch self {
        case .breakfast: 8 * 60
        case .lunch: 12 * 60 + 30
        case .dinner: 18 * 60 + 30
        }
    }

    /// The hours a meal counts as this one in. Compound's own choice.
    private var hours: Range<Int> {
        switch self {
        case .breakfast: 0..<11
        case .lunch: 11..<16
        case .dinner: 16..<24
        }
    }

    /// The ones to ask for from now. They wait in Notification Center without lighting the screen.
    static func reminders(
        meals: [MealLogModel], dayOff: Int?, quietUntil: Date?, now: Date, calendar: Calendar = .current
    ) -> [LocalReminder] {
        let today = calendar.startOfDay(for: now)
        let days = (0..<daysAhead).compactMap { calendar.date(byAdding: .day, value: $0, to: today) }
        let keys = Set(days.map(\.dayKey))
        // A day's total from Apple Health isn't any one meal.
        let logged = Dictionary(grouping: meals.filter { keys.contains($0.dayKey) && !$0.items.isEmpty && !$0.isHealthKitImport }, by: \.dayKey)
        let due = days.filter { calendar.component(.weekday, from: $0) != dayOff }.flatMap { day in
            let hoursLogged = (logged[day.dayKey] ?? []).map { calendar.component(.hour, from: $0.date) }
            return allCases.filter { meal in !hoursLogged.contains { meal.hours.contains($0) } }
                .map { (meal: $0, date: TrainingHabit.date($0.minutes, on: day, calendar: calendar)) }
        }
        return zip(ids, due.filter { $0.date > now && $0.date >= quietUntil ?? now }).map { id, due in
            LocalReminder(id: id, title: due.meal.title, body: due.meal.body, date: due.date, tab: .nutrition, interruptionLevel: .passive)
        }
    }
}

extension CoreInteractor {
    /// `isEnabled` is the switch as it was just set, before the saved settings say so.
    func refreshMealReminders(isEnabled: Bool? = nil) async {
        await scheduleMealReminders(isEnabled: isEnabled ?? privateUserSettings.isMealRemindersEnabled, meals: userMeals)
    }

    /// After a meal is logged or deleted, which the list may not show yet.
    @discardableResult
    func mealsChanged(logged: MealLogModel? = nil, deleted id: String? = nil) -> Task<Void, Never>? {
        guard privateUserSettings.isMealRemindersEnabled else { return nil }
        let meals = userMeals.filter { $0.mealId != id && $0.mealId != logged?.mealId } + [logged].compactMap { $0 }
        return Task { await scheduleMealReminders(isEnabled: true, meals: meals) }
    }

    private func scheduleMealReminders(isEnabled: Bool, meals: [MealLogModel]) async {
        let reminders = isEnabled && !isTrainingOnly
            ? MealReminder.reminders(meals: meals, dayOff: foodDayOff, quietUntil: remindersQuietUntil, now: Date()) : []
        await pushManager.setReminders(reminders, replacing: MealReminder.ids)
    }
}
