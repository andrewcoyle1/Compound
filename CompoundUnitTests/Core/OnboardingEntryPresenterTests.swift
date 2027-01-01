//
//  OnboardingEntryPresenterTests.swift
//  CompoundUnitTests
//

import Testing
import Foundation
import SwiftUI
@testable import Compound

/// The way into the app: the first screen and the subscription pitch.

/// Builds a user standing at a chosen point of onboarding, by filling in exactly the fields
/// `inferredOnboardingStep` reads before that point.
///
/// A fixed date of birth keeps the model stable between two reads of it — the shipped
/// `UserModel.mock` is computed from `Date()` and is not.
@MainActor
func onboardingStageUser(
    upTo step: OnboardingStep,
    userId: String = "user-1",
    isAnonymous: Bool? = false,
    weightKilograms: Double? = 80
) -> UserModel {
    let dateOfBirth = Calendar.current.date(from: DateComponents(year: 1990, month: 4, day: 12))
    // The order `inferredOnboardingStep` checks its fields in. Gym profile really does come before
    // the training mesocycle there, even though `OnboardingStep.orderIndex` lists them the other way.
    let order: [OnboardingStep] = [
        .completeAccountSetup, .healthDisclaimer, .goalSetting,
        .gymProfileSetup, .mesocycleSetup, .customiseProgram, .complete
    ]
    // Every step strictly before `step` has been answered; `step` itself has not, so the fields
    // that step fills in are the first ones left empty.
    func answered(_ other: OnboardingStep) -> Bool {
        guard let target = order.firstIndex(of: step), let candidate = order.firstIndex(of: other) else {
            return false
        }
        return candidate < target
    }

    let setupDone = answered(.completeAccountSetup)
    return UserModel(
        userId: userId,
        isAnonymous: isAnonymous,
        submittedDateOfBirth: setupDone ? dateOfBirth : nil,
        submittedGender: setupDone ? .male : nil,
        submittedHeightCentimeters: setupDone ? 180 : nil,
        submittedWeightKilograms: setupDone ? weightKilograms : nil,
        submittedExerciseFrequency: setupDone ? .threeToFour : nil,
        submittedDailyActivityLevel: setupDone ? .moderate : nil,
        submittedCardioFitnessLevel: setupDone ? .intermediate : nil,
        submittedCurrentGoalId: answered(.goalSetting) ? "goal-1" : nil,
        submittedActiveMesocycleId: answered(.mesocycleSetup) ? "program-1" : nil,
        submittedFavouriteGymProfileId: answered(.gymProfileSetup) ? "gym-1" : nil,
        didCompleteOnboarding: step == .complete,
        acceptedHealthDisclaimerVersion: answered(.healthDisclaimer) ? UserModel.currentHealthDisclaimerVersion : nil
    )
}

// MARK: - The first screen

/// The first screen: what to log first, and straight in. Nobody needs an account to start.
@MainActor
struct OnboardingWelcomePresenterTests {

    private final class Interactor: SpyGlobalInteractor, WelcomeInteractor {
        var currentUser: UserModel?
        var isPremium = true
        private(set) var firstLogs: [FirstLog] = []
        func setFirstLog(_ log: FirstLog) { firstLogs.append(log) }
    }

    private final class Router: SpyScreenRouter, WelcomeRouter {
        func showAuthView(delegate: AuthDelegate) { record(delegate.isWelcome ? "auth(welcome)" : "auth") }
        func showSubscriptionView() { record("subscription") }
        func switchToCoreModule() { record("coreModule") }
    }

    private struct Screen {
        let presenter: WelcomePresenter
        let interactor: Interactor
        let router: Router
    }

    private func makeScreen(user: UserModel? = nil, isPremium: Bool = true) -> Screen {
        let interactor = Interactor()
        interactor.currentUser = user
        interactor.isPremium = isPremium
        let router = Router()
        return Screen(presenter: WelcomePresenter(interactor: interactor, router: router), interactor: interactor, router: router)
    }

    private let anonymous = UserModel(userId: "user-1", isAnonymous: true)

    @Test("Test Starting Opens The App On What Was Picked")
    func testStarting() {
        let screen = makeScreen(user: anonymous)
        screen.presenter.onPicked(.meal)

        screen.presenter.onStartPressed()

        #expect(screen.interactor.firstLogs == [.meal])
        #expect(screen.router.shown == ["coreModule"])
    }

    @Test("Test Pressed Before The App Has Signed In, It Goes On Once It Has")
    func testWaiting() {
        let screen = makeScreen()
        screen.presenter.onStartPressed()
        #expect(screen.presenter.isWaiting)
        #expect(screen.router.shown.isEmpty)

        screen.interactor.currentUser = anonymous
        screen.presenter.onUserArrived()

        #expect(!screen.presenter.isWaiting)
        #expect(screen.interactor.firstLogs == [.workout])
        #expect(screen.router.shown == ["coreModule"])
    }

    @Test("Test A Start That Is Waited For Says What It Needs")
    func testNeedsSignal() {
        let screen = makeScreen()
        #expect(!screen.presenter.needsSignal)
        screen.presenter.onStartPressed()
        #expect(screen.presenter.needsSignal)

        let offline = makeScreen()
        offline.interactor.isOffline = true
        #expect(offline.presenter.needsSignal)
        offline.interactor.currentUser = anonymous
        #expect(!offline.presenter.needsSignal)
    }

    @Test("Test A Profile That Lands Unasked Moves On Only Somebody With An Account")
    func testArriving() {
        let new = makeScreen(user: anonymous)
        new.presenter.onUserArrived()
        #expect(new.router.shown.isEmpty)
        #expect(new.presenter.canSignIn)

        let known = makeScreen(user: UserModel(userId: "user-1", isAnonymous: false))
        known.presenter.onUserArrived()
        known.presenter.onUserArrived()
        #expect(known.router.shown == ["coreModule"])
        #expect(known.interactor.firstLogs.isEmpty)
        #expect(!known.presenter.canSignIn)
    }

    @Test("Test Where The App Is Paid For, That Comes First")
    func testSubscription() {
        let screen = makeScreen(user: anonymous, isPremium: false)
        screen.presenter.onStartPressed()
        #expect(screen.router.shown == ["subscription"])
    }

    @Test("Test Signing In From Here Comes Back Into The App")
    func testSigningIn() {
        let screen = makeScreen(user: anonymous)
        screen.presenter.onSignInPressed()
        #expect(screen.router.shown == ["auth(welcome)"])
    }

    @Test("Test Appearing And Disappearing Are Tracked Separately")
    func testTracking() {
        let screen = makeScreen()
        screen.presenter.onViewAppear(delegate: WelcomeDelegate())
        screen.presenter.onViewDisappear(delegate: WelcomeDelegate())
        #expect(screen.interactor.trackedScreenEventNames == ["WelcomeView_Appear"])
        #expect(screen.interactor.trackedEventNames == ["WelcomeView_Disappear"])
    }
}

// MARK: - The subscription pitch

/// The screen that explains the subscription before the paywall itself is shown.
@MainActor
struct OnboardingSubscriptionPresenterTests {

    private final class Interactor: SpyGlobalInteractor, SubscriptionInteractor {
        var signOutError: Error?
        private(set) var didSignOut = false
        func signOut() async throws {
            if let signOutError { throw signOutError }
            didSignOut = true
        }
    }

    private final class Router: SubscriptionRouter {
        let router: AnyRouter = TestRouting.anyRouter
        private(set) var paywallsShown: [Bool] = []
        private(set) var shown: [String] = []

        func showDevSettingsView() { shown.append("devSettings") }
        func showPaywall(isOnboarding: Bool) { paywallsShown.append(isOnboarding) }
        func showEditProfileView(delegate: EditProfileDelegate) { shown.append("account") }
        func switchToOnboardingModule() { shown.append("onboardingModule") }

        private(set) var alertTitles: [String] = []
        func showAlert(title: String, error: Error) { alertTitles.append(title) }
    }

    /// The paywall behaves differently inside onboarding — dismissing it has to continue the flow
    /// rather than drop the user into an app they have not set up.
    @Test("Continuing opens the paywall as part of onboarding")
    func testThePaywallIsOpenedAsPartOfOnboarding() {
        let interactor = Interactor()
        let router = Router()
        let presenter = SubscriptionPresenter(interactor: interactor, router: router)

        presenter.onContinuePressed()

        #expect(router.paywallsShown == [true])
        // The screen pitches the subscription; it must not skip past the paywall into setup.
        #expect(router.shown.isEmpty)
        #expect(interactor.trackedEventNames == ["SubscriptionInfoView_Navigate"])
    }

    /// Continue is the only control on the screen. The presenter keeps no "already pressed" state,
    /// so a second press has to be honoured rather than swallowed.
    @Test("Each press of continue opens the paywall again")
    func testEachPressOpensThePaywallAgain() {
        let router = Router()
        let presenter = SubscriptionPresenter(interactor: Interactor(), router: router)

        presenter.onContinuePressed()
        presenter.onContinuePressed()

        #expect(router.paywallsShown == [true, true])
    }

    /// Someone who will not subscribe can open their account, which reaches Delete Account,
    /// without paying.
    @Test("The account row opens the account")
    func testTheAccountRowOpensTheAccount() {
        let interactor = Interactor()
        let router = Router()
        let presenter = SubscriptionPresenter(interactor: interactor, router: router)

        presenter.onAccountPressed()

        #expect(router.shown == ["account"])
        #expect(interactor.trackedEventNames == ["SubscriptionInfoView_Account_Press"])
    }

    @Test("Signing out returns to the start of onboarding")
    func testSigningOutReturnsToTheStartOfOnboarding() async {
        let interactor = Interactor()
        let router = Router()
        let presenter = SubscriptionPresenter(interactor: interactor, router: router)

        presenter.onSignOutPressed()

        #expect(await TestManagers.eventually { router.shown == ["onboardingModule"] })
        #expect(interactor.didSignOut)
    }

    /// A failed sign-out leaves the person signed in, here, and says so.
    @Test("A failed sign out stays put and says so")
    func testAFailedSignOutStaysPutAndSaysSo() async {
        let interactor = Interactor()
        interactor.signOutError = URLError(.notConnectedToInternet)
        let router = Router()
        let presenter = SubscriptionPresenter(interactor: interactor, router: router)

        presenter.onSignOutPressed()

        #expect(await TestManagers.eventually { !router.alertTitles.isEmpty })
        #expect(router.alertTitles == ["Unable to Sign Out"])
        #expect(router.shown.isEmpty)
    }
}
