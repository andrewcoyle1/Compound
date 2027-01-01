//
//  CoreInteractor+Break.swift
//  Compound
//

import Foundation

/// A screen that shows who is away, or takes and ends a break.
@MainActor
protocol TrainingBreaking {
    var trainingBreaks: [TrainingBreak] { get }
    /// The day back, while the reader is away.
    var breakUntil: Date? { get }
    func friendAwayUntil(_ userId: String) -> Date?
    func refreshFriendStatuses() async
    func startBreak(until date: Date) async throws
    func endBreak() async throws
}

extension TrainingBreaking {
    /// For a conformer that knows of no breaks.
    var trainingBreaks: [TrainingBreak] { [] }
    var breakUntil: Date? { nil }
    func friendAwayUntil(_ userId: String) -> Date? { nil }
    func refreshFriendStatuses() async { }
    func startBreak(until date: Date) async throws { }
    func endBreak() async throws { }
}

extension CoreInteractor: TrainingBreaking {

    var trainingBreaks: [TrainingBreak] { privateUserSettings.trainingBreaks ?? [] }

    var breakUntil: Date? { privateUserSettings.breakUntil() }

    func friendAwayUntil(_ userId: String) -> Date? { friendStatusManager.awayUntil(userId) }

    /// Only of friends who follow back: nobody else is on the bar.
    func refreshFriendStatuses() async {
        guard let reader = currentUser else { return }
        await friendStatusManager.refresh(SharedBar.whoFollowBack(reader, among: followingUsers).map(\.userId))
    }

    func startBreak(until date: Date) async throws {
        try await updatePrivateUserSettings { $0.startBreak(until: date) }
        try shareBreak()
        await applyLocalReminderSettings()
    }

    func endBreak() async throws {
        try await updatePrivateUserSettings { $0.endBreak() }
        try shareBreak()
        await applyLocalReminderSettings()
    }

    private func shareBreak() throws {
        guard let userId else { return }
        try friendStatusManager.share(awayUntil: breakUntil, userId: userId)
    }

    /// For someone with no training days, whose own reminders come back only when the app is opened: one on the
    /// morning they are back. Training days have theirs from that day on.
    func refreshBreakReminder() async {
        guard let breakUntil, privateUserSettings.isComeBackRemindersEnabled, !hasTrainingReminders,
              let morning = Calendar.current.date(bySettingHour: 9, minute: 0, second: 0, of: breakUntil) else {
            await pushManager.setReminders([], replacing: [LocalReminder.trainingBreakId])
            return
        }
        await pushManager.setReminders([
            LocalReminder(
                id: LocalReminder.trainingBreakId, title: String(localized: "Your break is over"),
                body: String(localized: "Your plan is ready when you are."), date: morning, tab: .training
            )
        ], replacing: [LocalReminder.trainingBreakId])
    }
}
