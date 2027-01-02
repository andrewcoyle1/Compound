//
//  PushManager.swift
//  Compound
//
//  Created by Andrew Coyle on 02/10/2025.
//

import Foundation
import UserNotifications

@Observable
@MainActor
class PushManager {

    let logManager: LogManager?
    /// Nil where there is no Firebase: mocks, previews and tests.
    private let tokens: (any PushTokenService)?
    private let withdraw: @MainActor ([String]) -> Void
    private let clearDelivered: @MainActor () -> Void
    /// The token saved for the signed-in account.
    private(set) var savedToken: String?
    /// The last account's token going, which the next account's has to wait for.
    private var tokenRemoval: Task<Void, Never>?

    var isAuthorised: UNAuthorizationStatus = .notDetermined

    /// Where the last tapped push wants to go, held until someone who can navigate takes it. A tap
    /// that launches the app arrives before any screen is observing, so a broadcast alone was lost.
    private(set) var pendingDeepLink: DeepLink?

    /// Set by `CoreInteractor.logIn` once the sync engines are listening, cleared on sign-out. A
    /// link consumed before then would open a session the managers cannot fetch yet.
    private(set) var isReadyForDeepLinks = false

    /// Stores the destination of a tapped push, parsed by the caller with `DeepLink(pushUserInfo:)`.
    /// A payload with nowhere to go (nil) is ignored and leaves any earlier pending link alone.
    func storePendingDeepLink(_ link: DeepLink?) {
        guard let link else { return }
        pendingDeepLink = link
    }

    /// Hands over the pending link exactly once, and only once signed in.
    func consumePendingDeepLink() -> DeepLink? {
        guard isReadyForDeepLinks, let link = pendingDeepLink else { return nil }
        pendingDeepLink = nil
        return link
    }

    func setReadyForDeepLinks(_ ready: Bool) {
        isReadyForDeepLinks = ready
        if !ready { pendingDeepLink = nil }
    }

    init(
        logManager: LogManager? = nil,
        tokens: (any PushTokenService)? = nil,
        withdraw: @escaping @MainActor ([String]) -> Void = {
            UNUserNotificationCenter.current().removePendingNotificationRequests(withIdentifiers: $0)
        },
        clearDelivered: @escaping @MainActor () -> Void = PushManager.clearDeliveredAndBadge
    ) {
        self.logManager = logManager
        self.tokens = tokens
        self.withdraw = withdraw
        self.clearDelivered = clearDelivered
    }

    /// This device's push address, or nil when there is none yet.
    func currentToken() async -> String? {
        await tokenRemoval?.value
        return try? await tokens?.currentToken()
    }

    func didSaveToken(_ token: String) {
        savedToken = token
    }

    /// Leaves nothing of the account on the device: no reminder still to come, none already on the Lock
    /// Screen or counted on the icon, and no address its pushes could reach.
    func signOut() {
        setReadyForDeepLinks(false)
        withdraw(Self.accountReminderIDs)
        clearDelivered()
        savedToken = nil
        guard let tokens else { return }
        tokenRemoval = Task { try? await tokens.deleteToken() }
    }

    /// Everything this app schedules, all of it about the signed-in account's training and food.
    static let accountReminderIDs = [RestOverNotification.id, IdleWorkoutReminder.notificationId] + LocalReminder.allIds
    
    func checkPushNotificationAuthorisation() async throws -> UNAuthorizationStatus {
        self.isAuthorised = try await LocalNotifications.getNotificationStatus()
        return self.isAuthorised
    }

    func requestAuthorisation() async throws -> Bool {
        #if MOCK
        // The system's question stays up after the app closes, so one screen's would cover every later picture.
        if ProcessInfo.processInfo.arguments.contains("UI_TESTING") { return false }
        #endif
        let isAuthorised = try await LocalNotifications.requestAuthorization()
        logManager?.addUserProperties(dict: ["push_is_authorised": isAuthorised], isHighPriority: true)
        return isAuthorised
    }

    func canRequestAuthorisation() async -> Bool {
        await LocalNotifications.canRequestAuthorization()
    }
    
    func removeDeliveredNotifications(ids: [String]) {
        LocalNotifications.removeNotifications(ids: ids, pending: false, delivered: true)
    }

    func clearAllDeliveredNotifications() { clearDelivered() }

    static func clearDeliveredAndBadge() {
        LocalNotifications.removeAllDeliveredNotifications()
        Task {
            try? await UNUserNotificationCenter.current().setBadgeCount(0)
        }
    }
    
    /// Every pending request this app still means to deliver.
    /// ponytail: a new local notification must add its id here, or the next launch withdraws it.
    static var knownPendingIDs: Set<String> { Set(accountReminderIDs) }

    /// Withdraws what an older version left behind: the come-back reminders, and the meal reminders that
    /// repeated every day.
    func withdrawUnknownReminders() async {
        let pending = await UNUserNotificationCenter.current().pendingNotificationRequests().map(\.identifier)
        withdraw(pending.filter { !Self.knownPendingIDs.contains($0) })
    }

    func schedulePushNotification(delegate: PushNotificationDelegate) async throws {
        // Onboarding no longer asks for notifications, so the first feature that needs one does.
        // Today that is the rest timer. iOS shows the alert once; after that this is a no-op.
        if await canRequestAuthorisation() {
            _ = try? await requestAuthorisation()
        }
        let request = UNNotificationRequest(identifier: delegate.identifier, content: delegate.content, trigger: delegate.trigger)
        try await UNUserNotificationCenter.current().add(request)
    }

    // MARK: - Foreground presentation

    /// Types the Cloud Functions send for social activity (`data.type` in `functions/lib.js`).
    nonisolated static let socialPushTypes: Set<String> = [
        "like", "comment", "mention", "follow", "followAccepted", "follow_request", "nudge", "share",
        "challenge_complete", "challenge_added", "challenge_invited", "group_invited"
    ]

    /// How a notification shows while the app is in front. Social activity already appears in the
    /// app (the in-app banner and the bell's badge), so it goes quietly to Notification Center. The
    /// rest-over alert is silent here because the tracker plays its own sound and haptic.
    nonisolated static func foregroundPresentation(identifier: String, type: String?) -> UNNotificationPresentationOptions {
        if identifier == RestOverNotification.id { return [] }
        if let type, socialPushTypes.contains(type) { return [.list, .badge] }
        return [.banner, .sound, .badge]
    }

    enum Event: LoggableEvent {
        case remindersFail(error: Error)

        var eventName: String {
            switch self {
            case .remindersFail: return "PushMan_Reminders_Fail"
            }
        }

        var parameters: [String: Any]? {
            switch self {
            case .remindersFail(error: let error): return error.eventParameters
            }
        }

        var type: LogType {
            .severe
        }
    }
}

extension CoreInteractor {
    
    // MARK: PushManager
    
    var isAuthorised: UNAuthorizationStatus {
        pushManager.isAuthorised
    }
    
    func checkPushNotificationAuthorisation() async throws -> UNAuthorizationStatus {
        try await pushManager.checkPushNotificationAuthorisation()
    }
    
    func schedulePushNotification(delegate: PushNotificationDelegate) async throws {
        try await pushManager.schedulePushNotification(delegate: delegate)
    }

    func requestPushAuthorisation() async throws -> Bool {
        try await pushManager.requestAuthorisation()
    }
    
    func canRequestNotificationAuthorisation() async -> Bool {
        await pushManager.canRequestAuthorisation()
    }
    
    func removeDeliveredNotifications(ids: [String]) {
        pushManager.removeDeliveredNotifications(ids: ids)
    }

    func clearAllDeliveredNotifications() {
        pushManager.clearAllDeliveredNotifications()
    }

    /// Brings this device's local reminders into line with the private settings. Called once signed in, when
    /// the settings document is cached, and on each return to the app.
    func applyLocalReminderSettings() async {
        await pushManager.withdrawUnknownReminders()
        await refreshReminders()
        await forgetVisitedGyms()
    }

    /// Every reminder that what was just logged, or a break, can make needless.
    func refreshReminders() async {
        await refreshMealReminders()
        await refreshWeighInReminder()
        await refreshTrainingReminders()
        await refreshBreakReminder()
    }

    /// Nutrition calls this on its first visit. Meal reminders are off unless chosen, so it only
    /// keeps the device in step with the switch; the offer is `ReminderOfferFlow`'s.
    func scheduleMealReminderNotifications() async throws { await refreshMealReminders() }

    /// The switch is saved even when nothing can be scheduled (no permission yet): it takes effect at the
    /// next sign-in once notifications are allowed.
    func setMealReminders(isEnabled: Bool) async throws {
        try await updatePrivateUserSettings { $0.pushMealReminders = isEnabled }
        if isEnabled { endTrainingOnly() }
        await refreshMealReminders(isEnabled: isEnabled)
    }

    /// Sent by the server (`streakReminder` in `functions/`), so only the setting changes here.
    func setStreakReminder(isEnabled: Bool) async throws {
        try await updatePrivateUserSettings { $0.socialPushStreakReminder = isEnabled }
    }

    func consumePendingDeepLink() -> DeepLink? {
        pushManager.consumePendingDeepLink()
    }

    /// Called at the end of `logIn`: marks deep links routable and nudges a tab bar that is already
    /// on screen to take one waiting from a cold-start tap.
    func routePendingDeepLinkAfterLogIn() {
        pushManager.setReadyForDeepLinks(true)
        NotificationCenter.default.post(name: .pushNotification, object: nil)
    }

}

/// The alert text `functions/lib.js` sends as `loc-key` and `title-loc-key`. iOS looks each key up
/// in this app's string catalog when the push arrives, so spelling them here is what puts them in
/// the catalog to be translated. The social ones the Notifications screen already shows ("%@ liked
/// your workout") are not repeated. Arguments are strings, as loc-args are.
enum RemotePushCopy {
    static func catalogEntries(_ first: String, _ second: String) -> [String] {
        named(first, second) + nameless(first) + [
            String(localized: "One more session this week keeps your \(first)-week streak."),
            String(localized: "\(first) more sessions this week keep your \(second)-week streak."),
            String(localized: "Your Week"),
            String(localized: "Workouts this week: you \(first), your circle \(second).")
        ]
    }

    private static func named(_ first: String, _ second: String) -> [String] {
        [
            String(localized: "\(first) replied to your comment: \"\(second)\""),
            String(localized: "\(first) wants to follow you"),
            String(localized: "\(first) shared \"\(second)\""),
            String(localized: "\(first) added you to \"\(second)\""),
            String(localized: "\(first) added you to a challenge")
        ]
    }

    /// What somebody without a name did. They have a key each, because a name is an argument and never
    /// translated.
    private static func nameless(_ words: String) -> [String] {
        [
            String(localized: "Someone liked your workout"),
            String(localized: "Someone replied to your comment: \"\(words)\""),
            String(localized: "Someone commented: \"\(words)\""),
            String(localized: "Someone commented"),
            String(localized: "Someone mentioned you: \"\(words)\""),
            String(localized: "Someone mentioned you"),
            String(localized: "Someone started following you"),
            String(localized: "Someone wants to follow you"),
            String(localized: "Someone accepted your follow request"),
            String(localized: "Someone nudged you to train"),
            String(localized: "Someone shared \"\(words)\""),
            String(localized: "Someone shared a workout"),
            String(localized: "Someone added you to \"\(words)\""),
            String(localized: "Someone added you to a challenge"),
            String(localized: "Someone asks you to join a challenge"),
            String(localized: "Someone asks you to join a group")
        ]
    }
}
