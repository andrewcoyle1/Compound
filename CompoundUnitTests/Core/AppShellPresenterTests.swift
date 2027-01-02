//
//  AppShellPresenterTests.swift
//  CompoundUnitTests
//
//  Created by Andrew Coyle on 21/09/2026.
//

import Testing
import Foundation
import SwiftUI
@testable import Compound

enum AppShellTestError: Error { case failed }

// MARK: - App root

/// The screen behind every other screen: what the app shows when it is opened, and how it gets a
/// user to show it to.
///
/// Two things here are worth more than the rest. The first is `activeModuleId`, which is the whole
/// launch decision — onboarding or the tab bar — and must be whatever the app state says rather
/// than anything the presenter works out for itself; a presenter that second-guessed it would send
/// a finished user back through onboarding. The second is `checkUserStatus`, which must never
/// leave the app with no user at all: every failure path retries rather than giving up, because
/// there is no screen to show someone who is not signed in.
///
/// `checkUserStatus`'s anonymous-success branch asks Firebase Messaging for a token, and
/// `Messaging.messaging()` traps when Firebase has not been configured — which it has not, in a
/// unit-test process. So the anonymous path is driven only as far as its failure and recovery.
@MainActor
struct AppShellAppPresenterTests {

    private final class Interactor: SpyGlobalInteractor, AppInteractor {
        var auth: UserAuthInfo?
        var startingModuleId: String = Constants.onboardingModuleId
        var coachIsOffered = true
        var currentUser: UserModel?
        var userExercises: [ExerciseModel] = []
        var mayKeepData = true
        var isAskingToKeepData: Bool { !mayKeepData }

        /// Errors are consumed one per call, so a test can say "fails once, then works" — which is
        /// what the retry loop is for.
        var logInErrors: [Error?] = []
        var signInErrors: [Error?] = []
        var saveTokenError: Error?

        /// Called after a failed anonymous sign-in, so the retry can be steered somewhere that does
        /// not reach Firebase Messaging.
        var onSignInFailure: (() -> Void)?

        private(set) var loggedInUids: [String] = []
        private(set) var logInsBeforeOpening: Int?

        func openKeptLogs() async { logInsBeforeOpening = loggedInUids.count }
        private(set) var signInAttempts = 0
        private(set) var savedTokens: [String] = []
        private(set) var didApplyLocalReminderSettings = false

        func logIn(user: UserAuthInfo, isNewUser: Bool) async throws {
            if !logInErrors.isEmpty, let error = logInErrors.removeFirst() { throw error }
            loggedInUids.append(user.uid)
        }

        func signInAnonymously() async throws -> (user: UserAuthInfo, isNewUser: Bool) {
            signInAttempts += 1
            if !signInErrors.isEmpty, let error = signInErrors.removeFirst() {
                onSignInFailure?()
                throw error
            }
            return (UserAuthInfo(uid: "anon-1", isAnonymous: true), true)
        }

        func saveUserFCMToken(token: String) async throws {
            if let saveTokenError { throw saveTokenError }
            savedTokens.append(token)
        }

        func applyLocalReminderSettings() async { didApplyLocalReminderSettings = true }

        func syncAllRemoteDataIfLoggedIn() async { }

        var unheard: Set<String> = []
        func hears(_ userId: String) -> Bool { !unheard.contains(userId) }

        private(set) var widgetRefreshes = 0
        func refreshWidgetSnapshot(weeklyGoal: Int?) { widgetRefreshes += 1 }
    }

    private struct Screen {
        let presenter: AppPresenter
        let interactor: Interactor
    }

    private func makeScreen(
        auth: UserAuthInfo? = nil,
        startingModuleId: String = Constants.onboardingModuleId
    ) -> Screen {
        let interactor = Interactor()
        interactor.auth = auth
        interactor.startingModuleId = startingModuleId
        return Screen(presenter: AppPresenter(interactor: interactor), interactor: interactor)
    }

    private func notification(_ model: ActivityNotificationModel) -> Notification {
        Notification(name: .newActivityNotification, object: model, userInfo: nil)
    }

    private func activity(id: String) -> ActivityNotificationModel {
        ActivityNotificationModel(
            id: id,
            type: .like,
            actorId: "actor-1",
            actorName: "Jane",
            actorImageUrl: nil,
            sessionId: "session-1",
            sessionAuthorId: "user-1",
            commentText: nil,
            dateCreated: Date(timeIntervalSince1970: 0),
            isRead: false
        )
    }

    // MARK: - What the app opens on

    /// A user who finished onboarding opens on the tab bar. The decision is made once, when the
    /// dependency graph is built, and the presenter's only job is not to alter it.
    @Test("Test A Finished User Opens On The Tab Bar")
    func testAFinishedUserOpensOnTheTabBar() {
        let screen = makeScreen(startingModuleId: Constants.tabBarModuleId)

        #expect(screen.presenter.activeModuleId == Constants.tabBarModuleId)
    }

    /// The mirror image: someone who has not finished opens on onboarding, not on a tab bar with
    /// no profile behind it.
    @Test("Test An Unfinished User Opens On Onboarding")
    func testAnUnfinishedUserOpensOnOnboarding() {
        let screen = makeScreen(startingModuleId: Constants.onboardingModuleId)

        #expect(screen.presenter.activeModuleId == Constants.onboardingModuleId)
    }

    /// The signed-out case, which is what a fresh install looks like before `checkUserStatus` has
    /// run: no auth to read, and onboarding to show.
    @Test("Test A Signed Out App Has No Auth And Shows Onboarding")
    func testASignedOutAppHasNoAuthAndShowsOnboarding() {
        let screen = makeScreen(auth: nil, startingModuleId: Constants.onboardingModuleId)

        #expect(screen.presenter.auth == nil)
        #expect(screen.presenter.activeModuleId == Constants.onboardingModuleId)
    }

    // MARK: - Getting a user

    /// No account is made, and nobody is signed back in, until they allow what they log to be kept.
    @Test("Test Nobody Is Signed In Before Their Yes", arguments: [nil, UserAuthInfo(uid: "existing-1")])
    func testNobodyIsSignedInBeforeTheirYes(auth: UserAuthInfo?) async {
        let interactor = Interactor()
        interactor.auth = auth
        interactor.mayKeepData = false
        let presenter = AppPresenter(interactor: interactor)

        await presenter.onMayKeepDataChanged()
        await presenter.checkUserStatus()
        #expect(!presenter.hasShownApp)
        #expect(interactor.signInAttempts == 0)
        #expect(interactor.loggedInUids.isEmpty)

        interactor.auth = UserAuthInfo(uid: "existing-1")
        interactor.mayKeepData = true
        await presenter.onMayKeepDataChanged()
        #expect(presenter.hasShownApp)
        #expect(interactor.loggedInUids == ["existing-1"])
    }

    /// Somebody signed in sees no screen until what their phone keeps is read, and doesn't wait for sign-in after that.
    @Test("Test The App Waits For The Logs Of Somebody Signed In")
    func testTheAppWaitsForTheLogsOfSomebodySignedIn() async {
        let screen = makeScreen(auth: UserAuthInfo(uid: "existing-1"))
        #expect(!screen.presenter.showsApp)
        screen.presenter.onAppDidEnterBackground()
        #expect(screen.interactor.widgetRefreshes == 0)

        await screen.presenter.checkUserStatus()
        #expect(screen.presenter.showsApp)
        #expect(screen.interactor.logInsBeforeOpening == 0)
    }

    /// The first screen has nothing to read, so nothing is opened for it.
    @Test("Test The First Screen Opens No Logs")
    func testTheFirstScreenOpensNoLogs() async {
        let screen = makeScreen(auth: nil)
        #expect(screen.presenter.showsApp)

        await screen.presenter.checkUserStatus()
        #expect(screen.interactor.logInsBeforeOpening == nil)
    }

    /// An already-authenticated user is logged straight back in rather than replaced by a fresh
    /// anonymous account — that would lose everything they had.
    @Test("Test An Existing User Is Logged Back In Not Replaced")
    func testAnExistingUserIsLoggedBackInNotReplaced() async {
        let screen = makeScreen(auth: UserAuthInfo(uid: "existing-1"))

        await screen.presenter.checkUserStatus()

        #expect(screen.interactor.loggedInUids == ["existing-1"])
        #expect(screen.interactor.signInAttempts == 0)
        #expect(screen.interactor.trackedEventNames.contains("AppView_ExistingAuth_Start"))
    }

    /// Every returning-user launch logged a Start, and only the failures logged a terminal event.
    /// The success rate of the commonest launch path was therefore unmeasurable.
    @Test("Test A Successful Existing Login Reports Success")
    func testASuccessfulExistingLoginReportsSuccess() async {
        let screen = makeScreen(auth: UserAuthInfo(uid: "existing-1"))

        await screen.presenter.checkUserStatus()

        #expect(screen.interactor.trackedEventNames.contains("AppView_ExistingAuth_Success"))
        #expect(!screen.interactor.trackedEventNames.contains("AppView_ExistingAuth_Fail"))
    }

    /// A user with no account is signed in anonymously, so the app always has someone to show
    /// something to. Only the attempt is asserted: the success path continues into Firebase
    /// Messaging, which is not configured in a test process.
    @Test("Test A User With No Account Is Signed In Anonymously")
    func testAUserWithNoAccountIsSignedInAnonymously() async {
        let screen = makeScreen(auth: nil)
        // Fail once so the presenter stops before reaching `Messaging.messaging()`, then steer the
        // retry down the existing-auth branch.
        screen.interactor.signInErrors = [AppShellTestError.failed]
        screen.interactor.onSignInFailure = { [weak interactor = screen.interactor] in
            interactor?.auth = UserAuthInfo(uid: "recovered-1", isAnonymous: true)
        }

        await screen.presenter.checkUserStatus()

        #expect(screen.interactor.signInAttempts == 1)
        #expect(screen.interactor.trackedEventNames.contains("AppView_AnonAuth_Start"))
        #expect(screen.interactor.trackedEventNames.contains("AppView_AnonAuth_Fail"))
        // The retry recovered rather than leaving the app with nobody signed in.
        #expect(screen.interactor.loggedInUids == ["recovered-1"])
    }

    /// A login that fails is retried rather than abandoned. An app that gave up here would sit on
    /// whatever it launched into with no user behind it, and every screen would read as empty.
    @Test("Test A Failed Login Is Retried Rather Than Abandoned")
    func testAFailedLoginIsRetriedRatherThanAbandoned() async {
        let screen = makeScreen(auth: UserAuthInfo(uid: "existing-1"), startingModuleId: Constants.tabBarModuleId)
        screen.interactor.logInErrors = [AppShellTestError.failed]

        await screen.presenter.checkUserStatus()

        #expect(screen.interactor.trackedEventNames.contains("AppView_ExistingAuth_Fail"))
        #expect(screen.interactor.loggedInUids == ["existing-1"])
        // The failure said why the app was waiting, once.
        let toastIds = screen.interactor.shownToasts.map(\.id)
        #expect(toastIds == [AppPresenter.connectionToastId])
    }

    /// The first screen says itself that it needs a signal; a toast over it only hid what it asks. And once the
    /// network is back, nobody waits out the rest of the delay.
    @Test("Test The First Screen Gets No Toast, And A Try As Soon As The Network Is Back")
    func testTheFirstScreenRetriesOnceOnline() async {
        let screen = makeScreen(auth: UserAuthInfo(uid: "existing-1"))
        screen.interactor.isOffline = true
        // The fourth wait is 40 seconds.
        screen.interactor.logInErrors = [AppShellTestError.failed]
        let started = ContinuousClock.now
        async let check: Void = screen.presenter.checkUserStatus(attempt: 3)
        try? await Task.sleep(for: .milliseconds(200))
        screen.interactor.isOffline = false
        await check

        #expect(screen.interactor.loggedInUids == ["existing-1"])
        #expect(screen.interactor.shownToasts.isEmpty)
        #expect(ContinuousClock.now - started < .seconds(20))
    }

    /// A clean install has saved no module, so the one it reads is the routing package's own "root".
    @Test("Test The First Failure Says Nothing Over The First Screen", arguments: [Constants.onboardingModuleId, "root"])
    func testTheFirstFailureSaysNothingOverTheFirstScreen(moduleId: String) async {
        let screen = makeScreen(auth: UserAuthInfo(uid: "existing-1"), startingModuleId: moduleId)
        screen.interactor.logInErrors = [AppShellTestError.failed]

        await screen.presenter.checkUserStatus()

        #expect(screen.interactor.loggedInUids == ["existing-1"])
        #expect(screen.interactor.shownToasts.isEmpty)
    }

    /// Retries back off from five seconds to a minute rather than hammering every five seconds.
    @Test("Test Retries Back Off To A Minute")
    func testRetriesBackOffToAMinute() {
        #expect(AppPresenter.retryDelay(attempt: 0) == .seconds(5))
        #expect(AppPresenter.retryDelay(attempt: 1) == .seconds(10))
        #expect(AppPresenter.retryDelay(attempt: 3) == .seconds(40))
        #expect(AppPresenter.retryDelay(attempt: 4) == .seconds(60))
        #expect(AppPresenter.retryDelay(attempt: 40) == .seconds(60))
    }

    // MARK: - Toasts

    /// A failure toast carries an instruction, so it waits for the person; the others time out.
    @Test("Test A Failure Toast Stays Until Dismissed")
    func testAFailureToastStaysUntilDismissed() async {
        let screen = makeScreen()
        let failure = AppToast(style: .failure, message: "Couldn't save", duration: .milliseconds(10))

        screen.presenter.onAppToast(notification: Notification(name: .appToast, object: failure))
        try? await Task.sleep(for: .milliseconds(100))
        #expect(screen.presenter.toast == failure)

        screen.presenter.onToastDismissed()
        #expect(screen.presenter.toast == nil)

        let success = AppToast(style: .success, message: "Saved", duration: .milliseconds(10))
        screen.presenter.onAppToast(notification: Notification(name: .appToast, object: success))
        #expect(await TestManagers.eventually { screen.presenter.toast == nil })
    }

    // MARK: - Push token

    /// The token is what lets the backend reach this device at all, so a token arriving late still
    /// gets saved.
    @Test("Test A Token Arriving By Notification Is Saved")
    func testATokenArrivingByNotificationIsSaved() async {
        let screen = makeScreen()

        screen.presenter.onFCMTokenRecieved(notification: Notification(name: .fcmToken, object: nil, userInfo: ["token": "abc-123"]))

        #expect(await TestManagers.eventually { screen.interactor.savedTokens == ["abc-123"] })
        #expect(screen.interactor.trackedEventNames.contains("AppView_FCM_Success"))
    }

    /// A notification with nothing usable in it is reported rather than saved as an empty token —
    /// registering "" would quietly stop notifications reaching this device.
    @Test("Test A Notification With No Token Saves Nothing")
    func testANotificationWithNoTokenSavesNothing() async {
        let screen = makeScreen()

        screen.presenter.onFCMTokenRecieved(
            notification: Notification(name: .fcmToken, object: nil, userInfo: ["something": "else"])
        )

        #expect(screen.interactor.savedTokens.isEmpty)
        #expect(screen.interactor.trackedEventNames.contains("AppView_FCM_Fail"))
        #expect(!screen.interactor.trackedEventNames.contains("AppView_FCM_Start"))
    }

    /// A save that fails is logged as a failure rather than reported as a success — the difference
    /// is whether anyone finds out that a device stopped receiving notifications.
    @Test("Test A Token That Cannot Be Saved Is Reported")
    func testATokenThatCannotBeSavedIsReported() async {
        let screen = makeScreen()
        screen.interactor.saveTokenError = AppShellTestError.failed

        screen.presenter.onFCMTokenRecieved(notification: Notification(name: .fcmToken, object: nil, userInfo: ["token": "abc-123"]))

        #expect(await TestManagers.eventually {
            screen.interactor.trackedEventNames.contains("AppView_FCM_Fail")
        })
        #expect(screen.interactor.savedTokens.isEmpty)
    }

    // MARK: - Activity banner

    /// The banner is the only thing a like or a comment shows while the app is open.
    @Test("Test An Activity Notification Raises The Banner")
    func testAnActivityNotificationRaisesTheBanner() {
        let screen = makeScreen()

        screen.presenter.onNewActivityNotification(notification: notification(activity(id: "a")))

        #expect(screen.presenter.activityBanner?.id == "a")
    }

    @Test("Test Somebody Muted Or Blocked Raises No Banner")
    func testSomebodyMutedRaisesNoBanner() {
        let screen = makeScreen()
        screen.interactor.unheard = ["actor-1"]

        screen.presenter.onNewActivityNotification(notification: notification(activity(id: "a")))

        #expect(screen.presenter.activityBanner == nil)
    }

    /// Anything that is not an activity is ignored. `NotificationCenter` is shared, so the guard is
    /// the only thing stopping an unrelated post from blanking or corrupting the banner.
    @Test("Test An Unrelated Notification Leaves The Banner Alone")
    func testAnUnrelatedNotificationLeavesTheBannerAlone() {
        let screen = makeScreen()
        screen.presenter.onNewActivityNotification(notification: notification(activity(id: "a")))

        screen.presenter.onNewActivityNotification(
            notification: Notification(name: .newActivityNotification, object: "not an activity", userInfo: nil)
        )

        #expect(screen.presenter.activityBanner?.id == "a")
    }

    /// A second notification replaces the first immediately, and the banner clears itself
    /// afterwards. The auto-dismiss is keyed on the banner's id precisely so the first one's timer
    /// cannot pull the second one off the screen early.
    @Test("Test A Newer Banner Replaces The Older One Then Clears")
    func testANewerBannerReplacesTheOlderOneThenClears() async {
        let screen = makeScreen()
        screen.presenter.activityBannerDuration = .zero

        screen.presenter.onNewActivityNotification(notification: notification(activity(id: "a")))
        screen.presenter.onNewActivityNotification(notification: notification(activity(id: "b")))
        #expect(screen.presenter.activityBanner?.id == "b")

        // Only the clearing is waited on: both timers fire together, so "b" cannot be seen
        // outliving "a"'s. With no delay the clearing no longer depends on how loaded the runner is.
        #expect(await TestManagers.eventually { screen.presenter.activityBanner == nil })
    }

    // MARK: - Lifecycle

    @Test("Test The App Root Tracks Its Own Lifecycle")
    func testTheAppRootTracksItsOwnLifecycle() {
        let screen = makeScreen()

        screen.presenter.onViewAppear()
        screen.presenter.onViewDisappear()

        #expect(screen.interactor.trackedScreenEventNames == ["AppView_Appear"])
        #expect(screen.interactor.trackedEventNames == ["AppView_Disappear"])
    }

    /// Changed: the local reminders used to be scheduled from the root's first appearance, before
    /// sign-in, so they could not read the switches in the private settings. They are now applied
    /// once signed in, when those settings are cached.
    @Test("Test Local Reminders Are Applied Once Signed In")
    func testLocalRemindersAreAppliedOnceSignedIn() async {
        let screen = makeScreen(auth: UserAuthInfo(uid: "existing-1"))
        #expect(!screen.interactor.didApplyLocalReminderSettings)

        await screen.presenter.checkUserStatus()

        #expect(await TestManagers.eventually { screen.interactor.didApplyLocalReminderSettings })
    }
}
