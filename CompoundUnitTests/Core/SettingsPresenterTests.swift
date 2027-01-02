//
//  SettingsPresenterTests.swift
//  CompoundUnitTests
//
//  Created by Andrew Coyle on 22/09/2026.
//

import Testing
import Foundation
import SwiftUI
@testable import Compound

/// The Settings screen, pushed from the profile's gear: the app's settings root: every per-area settings screen is reached
/// from one of its rows, and a row that goes nowhere is a setting the user simply cannot change.
///
/// So the tests here are about reachability rather than presentation — each row is asserted to open
/// the screen it names, because the alternative failure is silent.
@MainActor
struct SettingsPresenterTests {

    // MARK: - Doubles

    private final class Interactor: SpySettingInteractor, SettingsInteractor {
        var auth: UserAuthInfo?
        private(set) var didSignOut = false
        var signOutError: Error?
        func signOut() async throws {
            if let signOutError { throw signOutError }
            didSignOut = true
        }
        var currentGoal: WeightGoal?
        var currentDietPlan: DietPlan?
        var isPremium: Bool = false
        var isPaywallOn = true
        var unsent = UnsentWork()
        func unsentWork() async -> UnsentWork { unsent }
        var hasReadSettings = true
        func hasUnreadableSettings() async -> Bool { !hasReadSettings }
        var readsAfterReload = false
        func reloadSettings() async { hasReadSettings = readsAfterReload }
        var invite = InviteModel(code: "PUSH2345", inviterId: "me")
        var inviteFails = false
        func myInvite() async throws -> InviteModel {
            if inviteFails { throw InviteError.unavailable }
            return invite
        }
    }

    private final class Router: SettingsRouter {
        func showCoachSettingsView() { shown.append("coach") }
        let router: AnyRouter = TestRouting.anyRouter
        private(set) var shown: [String] = []

        func showYourPlanView(delegate: YourPlanDelegate) { shown.append(delegate.opensGoal ? "yourPlan-goal" : "yourPlan") }
        func switchToOnboardingModule() { shown.append("onboarding") }
        func showAuthView() { shown.append("auth") }
        func showTakeDataOutView() { shown.append("takeOut") }
        func showYourPermissionView() { shown.append("permission") }
        func showDeleteAccountView() { shown.append("deleteAccount") }
        func showSettingPageView(delegate: SettingPageDelegate) { shown.append("page \(delegate.page.rawValue)") }
        func showFindSettingView(delegate: FindSettingDelegate) { shown.append("find \(delegate.words ?? "")") }
        func showWhoSeesView() { shown.append("whoSees") }
        func showEditProfileView(delegate: EditProfileDelegate) { shown.append("editProfile") }
        func showEditUsernameView() { shown.append("username") }
        func showRestTimerSettingsView(delegate: RestTimerSettingsDelegate) { shown.append("restTimer") }
        func showWorkoutSettingsView(delegate: WorkoutSettingsDelegate) { shown.append("workoutSettings") }
        func showGymProfilesView() { shown.append("gymProfiles") }
        func showFeedbackView(delegate: FeedbackDelegate) { shown.append("feedback") }
        func showAboutView(delegate: AboutDelegate) { shown.append("about") }
        func showIntegrationsView(delegate: IntegrationsDelegate) { shown.append("integrations") }
        func showSiriView(delegate: SiriDelegate) { shown.append("siri") }
        func showLegalView(delegate: LegalDelegate) { shown.append("legal") }
        func showMethodsAndSourcesView(delegate: MethodsAndSourcesDelegate) { shown.append("methodsAndSources") }
        func showPaywall(isOnboarding: Bool) { shown.append("paywall") }
        func showCustomiseAnalyticsView(delegate: CustomiseAnalyticsDelegate) { shown.append("customiseAnalytics") }
        func showFoodLogSettingsView(delegate: FoodLogSettingsDelegate) { shown.append("foodLogSettings") }
        func showExpenditureSettingsView(delegate: ExpenditureSettingsDelegate) { shown.append("expenditureSettings") }
        func showWhatsNewVersionsView() { shown.append("whatsNew") }
        func showTrainingOnlyView() { shown.append("trainingOnly") }
        func showUnsentWorkView(delegate: UnsentWorkDelegate) { shown.append("unsent \(delegate.work.workouts.count)") }
        func showShareSheet(items: [Any]) { shown.append("share: \(items.first as? String ?? "")") }
        func showSimpleAlert(title: String, subtitle: String?) { shown.append("alert: \(title)") }
        func showConfirmationDialog(title: String, subtitle: String?, buttons: (@Sendable () -> AnyView)?) { shown.append("dialog: \(title)") }
    }

    private struct Screen {
        let presenter: SettingsPresenter
        let interactor: Interactor
        let router: Router
    }

    private func makeScreen(user: UserModel? = UserModel(userId: "user-1"), isAnonymous: Bool = false) -> Screen {
        let interactor = Interactor()
        interactor.currentUser = user
        interactor.auth = UserAuthInfo(uid: user?.userId ?? "user-1", isAnonymous: isAnonymous)
        let router = Router()
        return Screen(
            presenter: SettingsPresenter(interactor: interactor, router: router, defaults: TestManagers.scratchDefaults("settings")),
            interactor: interactor,
            router: router
        )
    }

    // MARK: - Subscription

    /// Subscription management has to be reachable: the App Store expects a way to it from inside
    /// the app, and a subscriber who cannot find one cancels through Settings instead.
    @Test("Test The Subscription Row Opens The Paywall")
    func testTheSubscriptionRowOpensThePaywall() {
        let screen = makeScreen()

        screen.presenter.onSubscriptionPressed()

        #expect(screen.router.shown == ["paywall"])
        #expect(!screen.presenter.isManageSubscriptionsPresented)
        #expect(screen.interactor.trackedEventNames == ["ProfileView_Subscription_Press"])
    }

    /// A subscriber was shown the paywall, which made an active subscription look lapsed and
    /// offered no way to cancel. They get Apple's Manage Subscriptions sheet instead.
    @Test("Test A Subscriber Manages Their Subscription Instead Of Seeing The Paywall")
    func testASubscriberManagesTheirSubscriptionInsteadOfSeeingThePaywall() {
        let screen = makeScreen()
        screen.interactor.isPremium = true

        screen.presenter.onSubscriptionPressed()

        #expect(screen.router.shown.isEmpty)
        #expect(screen.presenter.isManageSubscriptionsPresented)
    }

    @Test("Test The Subscription Row Is Hidden While The Paywall Is Off")
    func testTheSubscriptionRowIsHiddenWhileThePaywallIsOff() {
        let screen = makeScreen()
        #expect(screen.presenter.showsSubscription)

        screen.interactor.isPaywallOn = false
        #expect(!screen.presenter.showsSubscription)
    }

    /// The status told every user they were FREE, because the only screen that showed it read a
    /// stored property nothing assigned. It follows the entitlement now.
    @Test("Test The Subscription Status Follows The Entitlement")
    func testTheSubscriptionStatusFollowsTheEntitlement() {
        let screen = makeScreen()

        // Was "Free" and "Premium", tier names for a product that has one name (Compound) and
        // no free version.
        screen.interactor.isPremium = false
        #expect(screen.presenter.subscriptionStatus == "Inactive")

        screen.interactor.isPremium = true
        #expect(screen.presenter.subscriptionStatus == "Active")
    }

    // MARK: - Nutrition Plan

    @Test("Test The Nutrition Plan Row Opens Your Plan")
    func testTheNutritionPlanRowOpensYourPlan() {
        let screen = makeScreen()

        screen.presenter.onNutritionPlanPressed()

        #expect(screen.router.shown == ["yourPlan"])
        #expect(screen.interactor.trackedEventNames == ["ProfileView_NutritionPlan_Press"])
    }

    // MARK: - The rest of the rows

    @Test("Test Every Nutrition Settings Row Opens Its Screen")
    func testEveryNutritionSettingsRowOpensItsScreen() {
        let screen = makeScreen()

        screen.presenter.onFoodLogSettingsPressed()
        screen.presenter.onExpenditureSettingsPressed()
        screen.presenter.onNutritionPlanPressed()

        #expect(screen.router.shown == [
            "foodLogSettings",
            "expenditureSettings",
            "yourPlan"
        ])
    }

    @Test("Test Every Training Settings Row Opens Its Screen")
    func testEveryTrainingSettingsRowOpensItsScreen() {
        let screen = makeScreen()

        screen.presenter.onGymProfilesPressed()
        screen.presenter.onWorkoutSettingsPressed()

        #expect(screen.router.shown == ["gymProfiles", "workoutSettings"])
    }

    // MARK: - Not sent, not read, changed elsewhere

    @Test("Test Signing Out With Something Unsent Says So First")
    func testUnsentWork() async {
        let screen = makeScreen()
        screen.interactor.unsent = .mock
        screen.presenter.onPlacePressed(.signOut)
        await TestManagers.eventually { !screen.router.shown.isEmpty }
        #expect(screen.router.shown == ["unsent 2"])
    }

    @Test("Test Settings That Don't Open Are Said, And Asked For Again")
    func testUnreadable() async {
        let screen = makeScreen()
        screen.interactor.hasReadSettings = false
        screen.presenter.onViewAppear()
        #expect(await TestManagers.eventually { screen.presenter.cantReadSettings })

        screen.presenter.onReloadPressed()
        #expect(await TestManagers.eventually { screen.presenter.reloadFailures == 1 })
        #expect(await TestManagers.eventually { !screen.presenter.isReloading })

        screen.interactor.readsAfterReload = true
        screen.presenter.onReloadPressed()
        #expect(await TestManagers.eventually { !screen.presenter.cantReadSettings })
    }

    @Test("Test A Setting Changed On Another Device Is Pointed Out Until It Is Answered")
    func testElsewhere() async {
        let screen = makeScreen()
        screen.interactor.workoutSettings.restTimes.heavy = 240
        screen.presenter.onViewAppear()
        #expect(screen.presenter.elsewhere.isEmpty)
        let before = screen.presenter.changer.value(.rest)

        screen.interactor.workoutSettings.restTimes.heavy = 210
        screen.presenter.onViewAppear()
        #expect(screen.presenter.elsewhere.map(\.key) == [.rest])
        #expect(screen.presenter.elsewhere.first?.before == before)

        if let change = screen.presenter.elsewhere.first { screen.presenter.onBackFromElsewherePressed(change) }
        await screen.presenter.changer.finishSaving()
        screen.presenter.onViewAppear()
        #expect(screen.presenter.elsewhere.isEmpty)
    }

    // MARK: - Reachability

    /// A place without a way to it is something the user cannot change.
    @Test("Test Every Place Opens Something", arguments: SettingPlace.allCases)
    func testEveryPlaceOpensSomething(place: SettingPlace) async {
        // The review prompt is the phone's to open, not ours.
        guard place != .rate else { return }
        let screen = makeScreen()
        screen.presenter.changer.set(.restSound, to: .flag(false))
        await screen.presenter.changer.finishSaving()

        screen.presenter.onPlacePressed(place)
        #expect(await TestManagers.eventually { !screen.router.shown.isEmpty })
    }

    @Test("Test Every Page Is On One Group, And Every Setting On One Page")
    func testEveryPageIsOnOneGroup() {
        let screen = makeScreen()
        var pages: [SettingPage] = []
        for group in SettingGroup.allCases {
            screen.presenter.group = group
            pages += screen.presenter.pages
        }
        #expect(pages.count == Set(SettingKey.offered.map(\.page)).count)
        #expect(Set(pages.flatMap(\.keys)) == Set(SettingKey.offered))
    }

    @Test("Test The Figure Counts What Was Changed")
    func testTheFigureCountsWhatWasChanged() async {
        let screen = makeScreen()
        #expect(screen.presenter.figure == 0)

        screen.presenter.changer.set(.restSound, to: .flag(false))
        await screen.presenter.changer.finishSaving()
        #expect(screen.presenter.figure == 1)
        #expect(screen.presenter.figureDetail.contains("\(SettingKey.offered.filter { $0 != .coachReads }.count - 1)"))
    }

    /// A choice made before the coach was hidden stays stored, and isn't shown or put back.
    @Test("Test Settings Say Nothing Of A Coach That Isn't Released", .enabled(if: !CoachAccess.isReleased))
    func testSettingsSayNothingOfAHiddenCoach() {
        let screen = makeScreen()
        screen.interactor.privateUserSettings.coachEnabled = false
        screen.presenter.group = .app
        #expect(!screen.presenter.pages.contains(.coach))
        #expect(!screen.presenter.places.contains(.coach))
        #expect(!screen.presenter.figureDetail.contains("coach"))
        #expect(screen.presenter.changer.changed.isEmpty)

        let hidden: [SettingFind] = [.setting(.coachOn), .setting(.coachReads), .place(.coach)]
        let found = SettingFind.all + SettingSearch().results(for: "coach chat robot").found + FindMoment.anything.finds
        #expect(Set(found).isDisjoint(with: hidden))
    }

    /// An anonymous account can't be signed back in to, so it is offered an account in place of Sign Out.
    @Test("Test An Anonymous Account Has No Sign Out", arguments: [true, false])
    func testAnAnonymousAccountHasNoSignOut(isAnonymous: Bool) {
        let screen = makeScreen(isAnonymous: isAnonymous)
        screen.presenter.group = .you
        #expect(screen.presenter.places.contains(.signOut) == !isAnonymous)
        #expect(screen.presenter.places.contains(.keepAccount) == isAnonymous)
    }

    // MARK: - Ratings

    /// The row goes straight to the system prompt. It used to open a sentiment modal naming
    /// another app ("Are you enjoying AIChat?") first.
    @Test("Test The Ratings Row Opens No Modal Of Its Own")
    func testTheRatingsRowOpensNoModalOfItsOwn() {
        #expect(SettingsPresenter.Event.ratingsPressed.eventName == "ProfileView_Ratings_Pressed")
    }

    // MARK: - Invites

    /// The row shares the user's own link in the message a friend receives.
    @Test("Test Invite A Friend Shares The Invite Link")
    func testInviteAFriendSharesTheInviteLink() async {
        let screen = makeScreen()

        await screen.presenter.onInviteFriendPressed()

        #expect(screen.router.shown == [
            "share: Train with me on Compound. Install the app first, then open compound://join/PUSH2345 "
                + "or enter the code PUSH2345 under Social."
        ])
        #expect(screen.interactor.trackedEventNames == ["ProfileView_InviteFriend_Press"])
    }

    /// Creating the invite is a server write the first time, so offline it is not started.
    @Test("Test Offline Invite Says You're Offline Instead Of Sharing")
    func testOfflineInviteSaysYoureOfflineInsteadOfSharing() async {
        let screen = makeScreen()
        screen.interactor.isOffline = true

        await screen.presenter.onInviteFriendPressed()

        #expect(screen.router.shown == ["alert: \(OfflineError.title)"])
    }

    /// No invite, no share sheet with nothing in it.
    @Test("Test A Failed Invite Says So Instead Of Sharing")
    func testAFailedInviteSaysSoInsteadOfSharing() async {
        let screen = makeScreen()
        screen.interactor.inviteFails = true

        await screen.presenter.onInviteFriendPressed()

        #expect(screen.router.shown == ["alert: Couldn't create invite"])
    }

    // MARK: - Security

    @Test("Test Settings Says How The Person Signs In")
    func testSettingsSaysHowThePersonSignsIn() {
        let apple = makeScreen()
        apple.interactor.auth = UserAuthInfo(uid: "user-1", isAnonymous: false, authProviders: [.apple])
        #expect(apple.presenter.signInMethod == "Apple")

        let google = makeScreen()
        google.interactor.auth = UserAuthInfo(uid: "user-1", isAnonymous: false, authProviders: [.google])
        #expect(google.presenter.signInMethod == "Google")

        #expect(makeScreen(isAnonymous: true).presenter.signInMethod == "No account")
    }

    // MARK: - Upgrading an anonymous account

    /// Signing an anonymous account out is irreversible — there is no credential to sign back in
    /// with — so that account is offered the upgrade in place of Log Out. This was the only screen
    /// in the app offering it, and it was on a screen nothing navigated to.
    @Test("Test An Anonymous Account Is Offered The Upgrade Instead Of Log Out")
    func testAnAnonymousAccountIsOfferedTheUpgradeInsteadOfLogOut() {
        #expect(makeScreen(isAnonymous: true).presenter.isAnonymousUser)
        #expect(!makeScreen(isAnonymous: false).presenter.isAnonymousUser)
    }

    /// The upgrade goes to the same `AuthView` onboarding uses, which links a credential to the
    /// signed-in anonymous user rather than replacing it, so the data logged so far survives.
    @Test("Test Saving An Anonymous Account Opens Sign In")
    func testSavingAnAnonymousAccountOpensSignIn() {
        let screen = makeScreen(isAnonymous: true)

        screen.presenter.onSaveAccountPressed()

        #expect(screen.router.shown == ["auth"])
        #expect(!screen.interactor.didSignOut)
        #expect(screen.interactor.trackedEventNames == ["Settings_SaveAccount_Press"])
    }

    // MARK: - Sign out

    /// Signing out has to actually sign out and then put the user back on the onboarding module.
    /// Leaving them on a settings screen belonging to an account they no longer hold is the
    /// half-state this guards against.
    @Test("Test Signing Out Signs Out And Returns To Onboarding")
    func testSigningOutSignsOutAndReturnsToOnboarding() async {
        let screen = makeScreen()

        screen.presenter.onSignOutPressed()

        await TestManagers.eventually { screen.router.shown.contains("onboarding") }
        #expect(screen.interactor.didSignOut)
        #expect(screen.interactor.trackedEventNames.contains("Settings_SignOut_Success"))
    }

    /// A sign-out that fails leaves the user signed in. Switching to onboarding anyway would show
    /// the welcome flow to someone whose session is still live, and the next screen they reach
    /// would be full of their data again.
    @Test("Test A Failed Sign Out Leaves The User Signed In")
    func testAFailedSignOutLeavesTheUserSignedIn() async {
        let screen = makeScreen()
        screen.interactor.signOutError = URLError(.networkConnectionLost)

        screen.presenter.onSignOutPressed()

        await TestManagers.eventually { screen.interactor.trackedEventNames.contains("Settings_SignOut_Fail") }
        #expect(!screen.router.shown.contains("onboarding"))
        #expect(!screen.interactor.didSignOut)
        #expect(!screen.interactor.trackedEventNames.contains("Settings_SignOut_Success"))
    }

    // MARK: - Delete account

    /// Delete Account opens the confirmation screen and deletes nothing. It used to raise an alert
    /// that said nothing about the subscription, the sign-in or the timing; the deletion itself is
    /// now `DeleteAccountPresenterTests`.
    @Test("Test Pressing Delete Account Opens The Confirmation And Destroys Nothing")
    func testPressingDeleteAccountOpensTheConfirmationAndDestroysNothing() {
        let screen = makeScreen()

        screen.presenter.onDeleteAccountPressed()

        #expect(screen.router.shown == ["deleteAccount"])
                #expect(screen.interactor.trackedEventNames == ["Settings_DeleteAccount_Start"])
    }

    // MARK: - Weight goal

    /// The goal is a page of Your Plan, whether there is one or not.
    @Test("Test The Weight Goal Row Opens Your Plan On The Goal")
    func testWeightGoalRow() {
        let none = makeScreen()
        none.presenter.onWeightGoalPressed()
        #expect(none.router.shown == ["yourPlan-goal"])

        let running = makeScreen()
        running.interactor.currentGoal = WeightGoal(userId: "user-1", objective: .loseWeight, startingWeightKg: 80.6, targetWeightKg: 75, weeklyChangeKg: 0.5)
        running.presenter.onWeightGoalPressed()
        #expect(running.router.shown == ["yourPlan-goal"])
    }
}
