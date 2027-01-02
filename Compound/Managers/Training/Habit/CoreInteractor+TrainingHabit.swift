//
//  CoreInteractor+TrainingHabit.swift
//  Compound
//
//  The training days: what is kept, what they wait on today, and the phone's own reminders for them.
//

import Foundation
import UserNotifications

/// A screen that works out what the training days wait on.
@MainActor
protocol TrainingHabitReading {
    /// Nil with no days picked, and while someone is on a break: then nothing is asked.
    func trainingAgenda(now: Date) -> TrainingHabitAgenda?
}

extension TrainingHabitReading {
    /// For a conformer that knows of no days.
    func trainingAgenda(now: Date) -> TrainingHabitAgenda? { nil }
}

/// The buttons on a training reminder.
enum TrainingReminderAction: String {
    case start = "training_start"
    case short = "training_short"
    case notToday = "training_not_today"

    /// On a day that was picked, and after one got away, when ten minutes come first.
    static let category = "training_reminder"
    static let lateCategory = "training_reminder_late"

    private var action: UNNotificationAction {
        switch self {
        case .start: UNNotificationAction(identifier: rawValue, title: String(localized: "Start"), options: .foreground)
        case .short: UNNotificationAction(identifier: rawValue, title: String(localized: "10 Minutes"), options: .foreground)
        case .notToday: UNNotificationAction(identifier: rawValue, title: String(localized: "Not Today"))
        }
    }

    static var categories: Set<UNNotificationCategory> {
        [
            UNNotificationCategory(identifier: category, actions: [start, short, notToday].map(\.action), intentIdentifiers: []),
            UNNotificationCategory(identifier: lateCategory, actions: [short, start, notToday].map(\.action), intentIdentifiers: [])
        ]
    }

    /// Where a button goes. Nil for the one that only puts the workout off.
    var deepLink: DeepLink? {
        switch self {
        case .start: .startWorkout
        case .short: .startShortWorkout
        case .notToday: nil
        }
    }
}

extension CoreInteractor: TrainingHabitReading {

    var trainingHabit: TrainingHabit? { privateUserSettings.trainingHabit }

    private func ownWorkouts(with finished: WorkoutSessionModel? = nil) -> [WorkoutSessionModel] {
        let others = workoutSessions.filter { $0.authorId == userId && $0.isFinishedWorkout && $0.id != finished?.id }
        return others + [finished].compactMap { $0 }
    }

    /// Asked on one of these, a day off needs no reason.
    private func isOnBreak(now: Date) -> Bool {
        remindersQuietUntil.map { $0 > now } == true || privateUserSettings.breakUntil(now: now) != nil
    }

    func trainingAgenda(now: Date) -> TrainingHabitAgenda? { trainingAgenda(now: now, with: nil) }

    private func trainingAgenda(now: Date, with finished: WorkoutSessionModel?) -> TrainingHabitAgenda? {
        guard let trainingHabit, !isOnBreak(now: now) else { return nil }
        var memory = reminderStore?.trainingMemory ?? TrainingHabitAgenda.Memory()
        // Nothing from before the day back was missed.
        if let back = privateUserSettings.lastBreakEnd(by: now), back > memory.changedOn ?? .distantPast { memory.changedOn = back }
        return TrainingHabitAgenda(
            habit: trainingHabit,
            goal: currentUser.map(CircleWeek.goal(for:)) ?? CircleWeek.defaultGoal,
            workouts: ownWorkouts(with: finished).map(\.dateCreated),
            memory: memory,
            now: now
        )
    }

    // MARK: - Changing it

    /// Picking was never answered, on this phone or another.
    var offersTrainingDays: Bool {
        guard let reminderStore else { return false }
        return !reminderStore.hasOfferedTrainingDays && privateUserSettings.trainingDays == nil
    }

    func markTrainingDaysOffered() { reminderStore?.hasOfferedTrainingDays = true }

    /// Nil gives the days up. The number of days is the weekly goal, so it isn't asked for twice.
    func setTrainingHabit(_ habit: TrainingHabit?) async throws {
        let old = trainingHabit
        let hadStreakReminder = privateUserSettings.socialPushStreakReminder == true
        let standsDown = habit?.reminds == true
        let returns = !standsDown && reminderStore?.streakReminderStoodDown == true
        try await updatePrivateUserSettings { settings in
            settings.setTrainingHabit(habit)
            if standsDown { settings.socialPushStreakReminder = false }
            if returns { settings.socialPushStreakReminder = true }
        }
        if standsDown, hadStreakReminder { reminderStore?.streakReminderStoodDown = true }
        if returns { reminderStore?.streakReminderStoodDown = false }
        markTrainingDaysOffered()
        if let habit, habit.days != old?.days || habit.minutes != old?.minutes { restartTrainingDays() }
        if let habit, habit.days != old?.days { try await updateWeeklySessionGoal(habit.days.count) }
        await applyLocalReminderSettings()
    }

    /// The moment was asked about, and is fine: what was missed before now is let go.
    func keepTrainingHabit() async {
        restartTrainingDays()
        await refreshTrainingReminders()
    }

    private func restartTrainingDays() {
        reminderStore?.trainingMemory = TrainingHabitAgenda.Memory(changedOn: Date())
    }

    /// Today's workout waits for tomorrow.
    func moveTrainingToTomorrow() async {
        guard trainingHabit != nil else { return }
        reminderStore?.trainingMemory.movedOn = Date()
        await refreshTrainingReminders()
    }

    // MARK: - The week before

    /// What became of last week, until it was told or this week has a workout in it.
    func weekNote(now: Date) -> WeekNote? {
        let told = reminderStore?.weekNoteTold
        guard let note = WeekNote(streak: weeklyStreak, now: now), told != note.week else { return nil }
        return note
    }

    func markWeekNoteTold(_ note: WeekNote) { reminderStore?.weekNoteTold = note.week }

    /// The workout that is next in the plan, and about how long it takes.
    func nextPlannedWorkout(with finished: WorkoutSessionModel? = nil) -> (name: String, minutes: Int)? {
        let sessions = ownWorkouts(with: finished)
        guard let run = activeMesocycleRun,
              let slot = MesocycleSchedule.progress(of: run, sessions: workoutSessions.filter { $0.id != finished?.id } + [finished].compactMap { $0 }).next
        else { return nil }
        let round = slot.cycleIndex + 1
        let seconds = TodaysWorkoutCardPresenter.estimatedDuration(
            of: slot.dayPlan, round: round, isLight: lightDay(for: slot.dayPlan.id, round: round, of: run.mesocycle) != nil, history: sessions
        )
        return (slot.dayPlan.name, TodaysWorkoutCardPresenter.aboutMinutes(seconds))
    }

    // MARK: - Reminders

    /// A workout began: what asks for one today goes, on this phone and, by the time it began, on the server.
    func noteWorkoutStarted() {
        removeDeliveredNotifications(ids: LocalReminder.trainingIds)
        Task {
            try? await updatePrivateUserSettings { $0.workoutStartedAt = Date() }
            await refreshTrainingReminders()
        }
    }

    /// It was thrown away, so today may still be waiting for one.
    func noteWorkoutDiscarded() {
        Task {
            guard activeSession == nil else { return }
            if privateUserSettings.workoutStartedAt != nil {
                try? await updatePrivateUserSettings { $0.workoutStartedAt = nil }
            }
            await refreshTrainingReminders()
        }
    }

    /// After a workout, a change to the days, or a new day. `finished` may not be saved yet.
    func refreshTrainingReminders(with finished: WorkoutSessionModel? = nil) async {
        let now = Date()
        var reminders: [LocalReminder] = []
        // On a break, those from the day back on.
        if let agenda = trainingAgenda(now: breakUntil ?? now, with: finished), !agenda.reminders.isEmpty {
            let next = nextPlannedWorkout(with: finished)
            let filled = finished == nil ? WeekNote(streak: weeklyStreak, now: now)?.filledRun : nil
            // Never in the middle of one.
            let isTraining = finished == nil && activeSession != nil
            let due = agenda.reminders.filter { !isTraining || !Calendar.current.isDate($0.date, inSameDayAs: now) }
            reminders = zip(LocalReminder.trainingIds, due).map { id, reminder in
                let words = TrainingReminderWords(reminder.reason, habit: agenda.habit, next: next, filledRun: filled)
                return LocalReminder(
                    id: id, title: words.title, body: words.body, date: reminder.date, tab: .today,
                    category: reminder.reason == .picked ? TrainingReminderAction.category : TrainingReminderAction.lateCategory
                )
            }
        }
        if finished != nil { removeDeliveredNotifications(ids: LocalReminder.trainingIds) }
        await pushManager.setReminders(reminders, replacing: LocalReminder.trainingIds)
    }
}

/// Each reminder, word for word. None of them says that something was missed.
struct TrainingReminderWords: Equatable {
    let title: String
    let body: String

    init(_ reason: TrainingHabitAgenda.ReminderReason, habit: TrainingHabit, next: (name: String, minutes: Int)?, filledRun: Int? = nil) {
        let counts = String(localized: "Ten minutes counts too.")
        switch reason {
        case .picked:
            if let filledRun {
                title = String(localized: "\(filledRun) weeks, and still going")
                body = next.map { String(localized: "A spare filled last week. \($0.name) is next.") } ?? String(localized: "A spare filled last week.")
            } else {
                title = String(localized: "\(habit.cue), I train")
                body = next.map { String(localized: "\($0.name) is next, about \($0.minutes) minutes.") } ?? counts
            }
        case .stillNext:
            title = next.map { String(localized: "\($0.name) is still next") } ?? String(localized: "Your workout is still next")
            body = counts
        case .lastOfWeek:
            title = String(localized: "One more makes your week")
            body = counts
        }
    }
}

/// Last week came up short: either a spare filled it, or the run ended there.
struct WeekNote: Equatable {
    enum Ending: Equatable {
        case filled(run: Int, spares: Int, nextSpareAt: Int?)
        case ended(run: Int)
    }

    /// The first instant of this week.
    let week: Date
    let ending: Ending

    /// The shortest run worth a word when it ends. Compound's own choice.
    static let shortestRun = 2

    /// Nil when last week met the goal or was empty, and once this week has a workout in it.
    init?(streak: WeeklyStreak, now: Date, calendar: Calendar = .current) {
        guard streak.sessionsThisWeek == 0, let week = calendar.dateInterval(of: .weekOfYear, for: now)?.start,
              let lastWeek = calendar.dateInterval(of: .weekOfYear, for: week.addingTimeInterval(-1))?.start else { return nil }
        self.week = week
        if streak.filledWeeks.last == lastWeek, streak.weeks >= Self.shortestRun {
            ending = .filled(run: streak.weeks, spares: streak.spares, nextSpareAt: streak.weeksToNextSpare.map { streak.weeks + $0 })
        } else if streak.endedLastWeek >= Self.shortestRun {
            ending = .ended(run: streak.endedLastWeek)
        } else {
            return nil
        }
    }

    var filledRun: Int? {
        if case .filled(let run, _, _) = ending { return run }
        return nil
    }
}
