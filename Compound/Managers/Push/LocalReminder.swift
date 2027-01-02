//
//  LocalReminder.swift
//  Compound
//
//  Reminders somebody asked for by name: when to weigh in, the day of food that gets away, the end of a
//  break. The phone sends them, and only this phone knows about them.
//

import Foundation
import UserNotifications

struct LocalReminder {
    let id: String
    let title: String
    let body: String
    let date: Date
    let tab: DeepLink.Tab
    /// The buttons it has, where it has any (`TrainingReminderAction`).
    var category: String?
    var interruptionLevel = UNNotificationInterruptionLevel.active

    /// The time of day it was asked for, in `userInfo`, for putting it off a day.
    static let minutesKey = "minutes_after_midnight"
    static let planBreakId = "plan_break_reminder"
    static let trainingBreakId = "training_break_reminder"
    static let habitDayId = "habit_day_reminder"
    /// A weigh-in reminder is asked for a day at a time, so that it can leave days out.
    static let weighInIds = (0..<WeighInReminder.daysAhead).map { "weigh_in_reminder_\($0)" }
    static let trainingIds = (0..<TrainingHabitAgenda.mostUnanswered).map { "training_reminder_\($0)" }
    static let allIds = [planBreakId, trainingBreakId, habitDayId] + MealReminder.ids + weighInIds + trainingIds

    var request: UNNotificationRequest {
        let content = UNMutableNotificationContent()
        content.title = title
        content.body = body
        content.sound = .default
        content.interruptionLevel = interruptionLevel
        content.userInfo = ["tab": tab.rawValue]
        let clock = Calendar.current.dateComponents([.hour, .minute], from: date)
        content.userInfo[Self.minutesKey] = (clock.hour ?? 0) * 60 + (clock.minute ?? 0)
        if let category { content.categoryIdentifier = category }
        let time = Calendar.current.dateComponents([.year, .month, .day, .hour, .minute], from: date)
        return UNNotificationRequest(identifier: id, content: content, trigger: UNCalendarNotificationTrigger(dateMatching: time, repeats: false))
    }
}

/// When to be asked to weigh in, and when not to be. Kept on this phone.
struct WeighInReminder: Codable, Equatable {
    var isOn = false
    /// After midnight.
    var minutes = 7 * 60 + 15
    /// No more in a week that has enough.
    var stopsAtEnough = true
    var skipsWeekends = false

    /// iOS keeps 64 of them for an app at most. Two weeks is as long as they last without it being opened.
    static let daysAhead = 14
    /// How many mornings the usual time is taken from, and how few are too few. Compound's own choice.
    static let morningsRead = 20
    static let fewestMornings = 3

    /// The times to ask at, from now. Never on a day already weighed.
    func dates(weighed: Set<Date>, enough: Int, now: Date, calendar: Calendar = .current) -> [Date] {
        guard isOn else { return [] }
        let today = calendar.startOfDay(for: now)
        return (0..<Self.daysAhead).compactMap { ahead in
            guard let day = calendar.date(byAdding: .day, value: ahead, to: today),
                  let time = calendar.date(bySettingHour: minutes / 60, minute: minutes % 60, second: 0, of: day),
                  time > now, !weighed.contains(day), !(skipsWeekends && calendar.isDateInWeekend(day)) else { return nil }
            if stopsAtEnough, let week = calendar.dateInterval(of: .weekOfYear, for: day),
               weighed.count(where: { $0 >= week.start && $0 < week.end }) >= enough { return nil }
            return time
        }
    }

    /// Before breakfast is the best time, and only worth saying at a time that can be.
    var words: String {
        minutes < Self.breakfastIsOver ? String(localized: "Step on the scale before breakfast.") : String(localized: "Step on the scale and log it.")
    }

    /// Ten in the morning. Compound's own choice.
    private static let breakfastIsOver = 10 * 60

    /// The middle one of the last mornings, to five minutes.
    static func usualMinutes(_ weighIns: [Date], calendar: Calendar = .current) -> Int? {
        let minutes = weighIns.sorted(by: >).prefix(morningsRead).map {
            calendar.component(.hour, from: $0) * 60 + calendar.component(.minute, from: $0)
        }.sorted()
        guard minutes.count >= fewestMornings else { return nil }
        return minutes[minutes.count / 2] / 5 * 5
    }
}

/// What was asked for, kept on this phone for each account.
@MainActor
struct ReminderStore {
    let userId: String
    var defaults: UserDefaults = .standard

    private func key(_ name: String) -> String { "\(name)_\(userId)" }

    var weighIn: WeighInReminder {
        get {
            defaults.data(forKey: key("weigh_in_reminder")).flatMap { try? JSONDecoder().decode(WeighInReminder.self, from: $0) } ?? WeighInReminder()
        }
        nonmutating set { defaults.set(try? JSONEncoder().encode(newValue), forKey: key("weigh_in_reminder")) }
    }

    /// The day of the week that isn't for logging food, 1 for Sunday.
    var foodDayOff: Int? {
        get { defaults.object(forKey: key("food_day_off")) as? Int }
        nonmutating set { defaults.set(newValue, forKey: key("food_day_off")) }
    }

    /// When somebody is asked what they ate that day, until it has passed.
    var foodReminderAt: Date? {
        get { defaults.object(forKey: key("food_reminder_at")) as? Date }
        nonmutating set { defaults.set(newValue, forKey: key("food_reminder_at")) }
    }

    /// What only this phone knows about the training days.
    var trainingMemory: TrainingHabitAgenda.Memory {
        get {
            defaults.data(forKey: key("training_habit_memory"))
                .flatMap { try? JSONDecoder().decode(TrainingHabitAgenda.Memory.self, from: $0) } ?? TrainingHabitAgenda.Memory()
        }
        nonmutating set { defaults.set(try? JSONEncoder().encode(newValue), forKey: key("training_habit_memory")) }
    }

    /// Picking days was offered once, and isn't again.
    var hasOfferedTrainingDays: Bool {
        get { defaults.bool(forKey: key("training_days_offered")) }
        nonmutating set { defaults.set(newValue, forKey: key("training_days_offered")) }
    }

    /// The evening streak reminder was on before the training reminders took its place.
    var streakReminderStoodDown: Bool {
        get { defaults.bool(forKey: key("streak_reminder_stood_down")) }
        nonmutating set { defaults.set(newValue, forKey: key("streak_reminder_stood_down")) }
    }

    /// The week that was told what became of the one before it.
    var weekNoteTold: Date? {
        get { defaults.object(forKey: key("week_note_told")) as? Date }
        nonmutating set { defaults.set(newValue, forKey: key("week_note_told")) }
    }

    /// Until when the next block waits.
    var planBreakUntil: Date? {
        get { defaults.object(forKey: key("plan_break_until")) as? Date }
        nonmutating set { defaults.set(newValue, forKey: key("plan_break_until")) }
    }
}

extension PushManager {
    /// These in place of the ones with `ids`.
    func setReminders(_ reminders: [LocalReminder], replacing ids: [String]) async {
        let center = UNUserNotificationCenter.current()
        center.removePendingNotificationRequests(withIdentifiers: ids)
        // Adding one without permission throws, and logged a failure on every launch.
        guard !reminders.isEmpty, let status = try? await checkPushNotificationAuthorisation(),
              [.authorized, .provisional, .ephemeral].contains(status) else { return }
        for reminder in reminders {
            do {
                try await center.add(reminder.request)
            } catch {
                logManager?.trackEvent(event: Event.remindersFail(error: error))
                return
            }
        }
    }
}

extension CoreInteractor {

    var reminderStore: ReminderStore? { userId.map { ReminderStore(userId: $0) } }

    /// Whether a reminder would be seen. Asks, the first time.
    func allowsReminders() async -> Bool {
        if await pushManager.canRequestAuthorisation() { _ = try? await pushManager.requestAuthorisation() }
        let status = try? await pushManager.checkPushNotificationAuthorisation()
        return status == .authorized || status == .provisional || status == .ephemeral
    }

    // MARK: - Weighing in

    var weighInReminder: WeighInReminder { reminderStore?.weighIn ?? WeighInReminder() }

    func setWeighInReminder(_ reminder: WeighInReminder) async {
        reminderStore?.weighIn = reminder
        if reminder.isOn { endTrainingOnly() }
        await pushManager.setReminders(weighInReminders(reminder), replacing: LocalReminder.weighInIds)
    }

    /// After a weigh-in, or a new day: the ones it makes needless go.
    func refreshWeighInReminder() async {
        let reminder = weighInReminder
        guard reminder.isOn else { return }
        await pushManager.setReminders(isTrainingOnly ? [] : weighInReminders(reminder), replacing: LocalReminder.weighInIds)
    }

    private func weighInReminders(_ reminder: WeighInReminder) -> [LocalReminder] {
        let calendar = Calendar.current
        let quietUntil = remindersQuietUntil ?? .distantPast
        let weighed = Set(bodyMeasurements.filter { $0.deletedAt == nil && $0.weightKg != nil }.map { calendar.startOfDay(for: $0.date) })
        let dates = reminder.dates(weighed: weighed, enough: Habit.enoughWeighIns, now: Date()).filter { $0 >= quietUntil }
        return zip(LocalReminder.weighInIds, dates).map { id, date in
            LocalReminder(id: id, title: String(localized: "Weigh In"), body: reminder.words, date: date, tab: .progress)
        }
    }

    // MARK: - A day of food

    var foodDayOff: Int? { reminderStore?.foodDayOff }

    func setFoodDayOff(_ weekday: Int?) {
        reminderStore?.foodDayOff = weekday
        Task { await refreshMealReminders() }
    }

    /// The one still to come, or nil.
    var foodReminderAt: Date? { reminderStore?.foodReminderAt.flatMap { $0 > Date() ? $0 : nil } }

    func cancelFoodReminder() async {
        reminderStore?.foodReminderAt = nil
        await pushManager.setReminders([], replacing: [LocalReminder.habitDayId])
    }

    func remindOfFood(at date: Date) async {
        reminderStore?.foodReminderAt = date
        await pushManager.setReminders([
            LocalReminder(
                id: LocalReminder.habitDayId, title: String(localized: "What did you eat today?"),
                body: String(localized: "This is the day that tends to get away."), date: date, tab: .nutrition
            )
        ], replacing: [LocalReminder.habitDayId])
    }

    // MARK: - Breaks

    /// Nothing is asked before then: a break between blocks has an end, and one from logging hasn't yet.
    var remindersQuietUntil: Date? { openLoggingBreak != nil ? .distantFuture : planBreakUntil }

    var planBreakUntil: Date? { reminderStore?.planBreakUntil }

    func startPlanBreak(until date: Date, next: String?) async {
        reminderStore?.planBreakUntil = date
        await pushManager.setReminders([
            LocalReminder(
                id: LocalReminder.planBreakId, title: String(localized: "Your break is over"),
                body: next.map { String(localized: "\($0) is ready when you are.") } ?? String(localized: "Your plan is ready when you are."),
                date: date, tab: .training
            )
        ], replacing: [LocalReminder.planBreakId])
        await refreshReminders()
    }

    func endPlanBreak() async {
        guard planBreakUntil != nil else { return }
        reminderStore?.planBreakUntil = nil
        await pushManager.setReminders([], replacing: [LocalReminder.planBreakId])
        await refreshReminders()
    }
}
