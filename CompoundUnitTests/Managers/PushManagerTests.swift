//
//  PushManagerTests.swift
//  CompoundUnitTests
//
//  Created by Andrew Coyle on 22/09/2026.
//

import Testing
import Foundation
import UserNotifications
@testable import Compound

/// What can be read without asking `UNUserNotificationCenter`, which isn't injected: the identifiers, the
/// delegate a caller fills in, how a push shows, its words, and the events.
@MainActor
struct PushManagerTests {

    /// Anything pending that this version does not know was left by an older one and is withdrawn, which is
    /// how the come-back reminders and the daily meal reminders go. What it does know has to survive that.
    @Test("Test The Known Pending Ids Cover Every Local Notification And No Older One")
    func testTheKnownPendingIds() {
        let known = PushManager.knownPendingIDs
        #expect(known.isSuperset(of: LocalReminder.allIds + [RestOverNotification.id, IdleWorkoutReminder.notificationId]))
        #expect(known.isSuperset(of: MealReminder.ids))
        #expect(known.isDisjoint(with: ["come_back_1", "meal_reminder_breakfast", "meal_reminder_lunch", "meal_reminder_dinner"]))
    }

    // MARK: - Foreground presentation

    /// Social activity already shows in the app, so it goes to Notification Center quietly; the
    /// rest-over alert shows nothing (the tracker has its own); anything else keeps its banner.
    @Test("Test Social Pushes Go Quietly To The List While The App Is In Front")
    func testForegroundPresentation() {
        for type in ["like", "comment", "mention", "follow", "followAccepted", "follow_request", "nudge", "share", "challenge_complete", "challenge_added"] {
            #expect(PushManager.foregroundPresentation(identifier: "x", type: type) == [.list, .badge])
        }
        #expect(PushManager.foregroundPresentation(identifier: RestOverNotification.id, type: nil) == [])
        #expect(PushManager.foregroundPresentation(identifier: "x", type: "streakReminder") == [.banner, .sound, .badge])
        #expect(PushManager.foregroundPresentation(identifier: "x", type: nil) == [.banner, .sound, .badge])
    }

    /// The server's catalog keys have to format to the English `functions/lib.js` sends beside them.
    @Test("Test The Server's Push Copy Formats As The Server Writes It")
    func testRemotePushCopyMatchesTheServer() {
        let entries = RemotePushCopy.catalogEntries("Jane", "Hi")
        #expect(entries.contains("Jane replied to your comment: \"Hi\""))
        #expect(entries.contains("Jane wants to follow you"))
        #expect(entries.contains("Workouts this week: you Jane, your circle Hi."))
    }

    /// Somebody with no name has keys of their own, because a name is never translated.
    @Test("Test The Push Copy Has Words For Somebody Without A Name")
    func testRemotePushCopyWithoutAName() {
        let entries = RemotePushCopy.catalogEntries("Hi", "")
        #expect(entries.contains("Someone commented: \"Hi\""))
        #expect(entries.contains("Someone added you to a challenge"))
    }

    /// Each kind the server names needs a category here, or a phone that hides previews says "Notification".
    @Test("Test Every Social Push Has A Category")
    func testEverySocialPushHasACategory() {
        let identifiers = Set(PushCategory.categories.map(\.identifier))
        #expect(identifiers.isSuperset(of: PushManager.socialPushTypes.map { "social_\($0)" }))
        #expect(identifiers.isSuperset(of: ["streak_reminder", "weekly_digest"]))
        #expect(PushCategory.categories.allSatisfy { !$0.hiddenPreviewsBodyPlaceholder.isEmpty })
    }

    @Test("Test A Tap On The End Of A Rest Opens The Workout")
    func testRestOverOpensTheWorkout() {
        let delegate = PushNotificationDelegate(
            identifier: RestOverNotification.id, title: "Rest Complete", subtitle: "", triggerDate: .now, deepLink: WidgetSnapshotStore.workoutURL
        )
        #expect(DeepLink(pushUserInfo: delegate.content.userInfo) == .workout)
    }

    // MARK: - The delegate a caller fills in

    /// The only content a caller supplies. Its defaults are what every call site that omits them
    /// gets: a sound, no badge, and a notification that fires once.
    @Test("Test A Notification Delegate Defaults To A One Off Sounding Notification")
    func testANotificationDelegateDefaultsToAOneOffSoundingNotification() {
        let triggerDate = Date(timeIntervalSince1970: 1_700_000_000)

        let delegate = PushNotificationDelegate(
            identifier: "rest-timer",
            title: "Rest over",
            subtitle: "Back to it.",
            triggerDate: triggerDate
        )

        #expect(delegate.identifier == "rest-timer")
        #expect(delegate.title == "Rest over")
        #expect(delegate.subtitle == "Back to it.")
        #expect(delegate.triggerDate == triggerDate)
        #expect(delegate.sound)
        #expect(delegate.badge == nil)
        #expect(delegate.repeats == false)
        #expect(delegate.interruptionLevel == .active)
        #expect(delegate.content.sound != nil)
    }

    /// "Rest Complete" is Time Sensitive, and with "Play Sound" off it is still delivered: a banner
    /// with no sound, so a locked phone still shows the rest ended.
    @Test("Test A Silent Time Sensitive Notification Keeps Its Banner And Drops Its Sound")
    func testASilentTimeSensitiveNotification() {
        let delegate = PushNotificationDelegate(
            identifier: RestOverNotification.id,
            title: "Rest Complete",
            subtitle: "Next: Squat",
            triggerDate: Date(timeIntervalSince1970: 1_700_000_000),
            sound: false,
            interruptionLevel: .timeSensitive
        )

        let content = delegate.content
        #expect(content.sound == nil)
        #expect(content.title == "Rest Complete")
        #expect(content.body == "Next: Squat")
        #expect(content.interruptionLevel == .timeSensitive)
    }

    /// A repeating notification with a badge is the other shape in use. `AnyNotificationContent`,
    /// which `schedulePushNotification` maps these onto, keeps its properties internal to its own
    /// package, so the mapping itself cannot be read back from here — only the values handed to it.
    @Test("Test A Notification Delegate Carries Every Value It Was Given")
    func testANotificationDelegateCarriesEveryValueItWasGiven() {
        let triggerDate = Date(timeIntervalSince1970: 1_700_000_000)

        let delegate = PushNotificationDelegate(
            identifier: "daily-weigh-in",
            title: "Weigh in",
            subtitle: "Same time each morning.",
            triggerDate: triggerDate,
            sound: false,
            badge: 2,
            repeats: true
        )

        #expect(delegate.sound == false)
        #expect(delegate.badge == 2)
        #expect(delegate.repeats)
    }

    // MARK: - Authorisation state

    /// The manager reports not-determined until something asks the system, and nothing about
    /// building it asks. Screens gate the "turn on notifications" prompt on this, so a manager
    /// that claimed to be authorised before checking would hide the prompt from a user who had
    /// never been asked.
    @Test("Test Authorisation Is Undetermined Until Something Checks")
    func testAuthorisationIsUndeterminedUntilSomethingChecks() {
        #expect(TestManagers.pushManager().isAuthorised == .notDetermined)
        #expect(TestManagers.pushManager(logManager: LogManager(services: [])).isAuthorised == .notDetermined)
    }

    // MARK: - Events

    /// The failure event is the only trace an unscheduled reminder leaves, so it has to carry enough
    /// to tell one cause from another rather than only that something went wrong.
    @Test("Test A Failed Reminder Reports What Went Wrong")
    func testAFailedReminderReportsWhatWentWrong() throws {
        let event = PushManager.Event.remindersFail(error: URLError(.notConnectedToInternet))
        #expect(event.eventName == "PushMan_Reminders_Fail")
        #expect(event.type == .severe)

        let parameters = try #require(event.parameters)
        #expect(parameters["error_domain"] as? String == URLError.errorDomain)
        #expect(parameters["error_code"] as? Int == URLError.Code.notConnectedToInternet.rawValue)
        #expect(parameters["error_description"] != nil)
    }
}
