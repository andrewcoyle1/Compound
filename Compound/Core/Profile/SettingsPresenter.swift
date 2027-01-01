//
//  SettingsPresenter.swift
//  Compound
//
//  Created by Andrew Coyle on 21/10/2025.
//

import SwiftUI

@Observable
@MainActor
class SettingsPresenter {
    private let interactor: SettingsInteractor
    let router: SettingsRouter
    let changer: SettingChanger

    var group: SettingGroup = .yours
    /// The setting open over the page.
    var openKey: SettingKey?

    var currentGoal: WeightGoal? {
        interactor.currentGoal
    }

    var currentDietPlan: DietPlan? {
        interactor.currentDietPlan
    }

    /// Changed on another device since this phone last showed them.
    private(set) var elsewhere: [SettingElsewhere] = []
    private let defaults: UserDefaults

    private var isUnreadable = false
    private(set) var isReloading = false
    private(set) var reloadFailures = 0

    init(
        interactor: SettingsInteractor,
        router: SettingsRouter,
        defaults: UserDefaults = .standard
    ) {
        self.defaults = defaults
        self.interactor = interactor
        self.router = router
        changer = SettingChanger(interactor: interactor, router: router)
    }

    var isOffline: Bool { interactor.isOffline }

    func onViewAppear() {
        changer.onAppear()
        interactor.trackScreenEvent(event: Event.onAppear)
        lookElsewhere()
        Task { isUnreadable = await interactor.hasUnreadableSettings() }
    }

    // MARK: - Changed somewhere else

    private var seen: SeenSettings? { interactor.currentUser.map { SeenSettings(userId: $0.userId, defaults: defaults) } }

    private func lookElsewhere() {
        guard let seen, interactor.hasReadSettings else { return }
        elsewhere = seen.elsewhere(now: changer.value, ours: changer.ours)
    }

    func onKeepElsewherePressed(_ change: SettingElsewhere) {
        settle(change, as: change.now)
    }

    func onBackFromElsewherePressed(_ change: SettingElsewhere) {
        changer.set(change.key, to: change.before)
        settle(change, as: change.before)
    }

    private func settle(_ change: SettingElsewhere, as value: SettingValue) {
        seen?.keep(value, for: change.key)
        elsewhere.removeAll { $0.key == change.key }
    }

    // MARK: - Settings that don't open

    /// Goes by itself if they turn up.
    var cantReadSettings: Bool { isUnreadable && !interactor.hasReadSettings }

    func onReloadPressed() {
        guard !isReloading else { return }
        isReloading = true
        interactor.trackEvent(eventName: "Settings_Reload", parameters: nil, type: .analytic)
        Task {
            await interactor.reloadSettings()
            isUnreadable = await interactor.hasUnreadableSettings()
            if cantReadSettings { reloadFailures += 1 }
            isReloading = false
        }
    }

    func unsentWork() async -> UnsentWork { await interactor.unsentWork() }

    func onViewDisappear() {
        interactor.trackEvent(event: Event.onDisappear)
    }

    /// The goal's objective, or "Not Set" when there is none, which is the cue to set one.
    var weightGoalStatus: String {
        currentGoal?.objective.description ?? String(localized: "Not Set")
    }

    func onWeightGoalPressed() {
        router.showYourPlanView(delegate: YourPlanDelegate(opensGoal: true))
    }

    func onGymProfilesPressed() {
        router.showGymProfilesView()
    }

    func onWorkoutSettingsPressed() {
        router.showWorkoutSettingsView(delegate: WorkoutSettingsDelegate())
    }

    /// Whether the coach is offered, its chats and the permission behind them.
    func onCoachPressed() {
        router.showCoachSettingsView()
    }

    func onIntegrationsPressed() {
        router.showIntegrationsView(delegate: IntegrationsDelegate())
    }

    func onSiriPressed() {
        router.showSiriView(delegate: SiriDelegate())
    }

    /// With the paywall off there is no subscription to show or manage.
    var showsSubscription: Bool { interactor.isPaywallOn }

    /// What the user is paying for, shown on the Subscription row.
    ///
    /// The screen that used to state this read a stored property nothing ever assigned, so it said
    /// FREE to everyone, premium subscribers included. This reads the entitlement directly.
    var subscriptionStatus: String {
        // "Premium" and "Free" named tiers that do not exist: there is one product, Compound, and
        // no free version.
        interactor.isPremium ? String(localized: "Active") : String(localized: "Inactive")
    }

    /// Apple's Manage Subscriptions sheet: plan, price, renewal date, cancel. Bound by the view.
    var isManageSubscriptionsPresented: Bool = false

    /// A subscriber is shown their subscription, not sold one: the paywall made an active
    /// subscription look lapsed and offered no way to cancel.
    func onSubscriptionPressed() {
        interactor.trackEvent(eventName: "ProfileView_Subscription_Press", parameters: nil, type: .analytic)
        if interactor.isPremium {
            isManageSubscriptionsPresented = true
        } else {
            router.showPaywall(isOnboarding: false)
        }
    }

    // MARK: - Community & Support

    /// Support was an empty closure, and email is support that exists today — no hosted help desk
    /// needed. This is now the app's only way to contact us: the "Contact us" row that opened the
    /// same mailto: sat on a screen nothing navigated to.
    func onSupportPressed() {
        interactor.trackEvent(eventName: "ProfileView_Support_Press", parameters: nil, type: .analytic)
        let emailString = "mailto:\(Constants.supportEmail)"
        guard let url = URL(string: emailString), UIApplication.shared.canOpenURL(url) else {
            router.showSimpleAlert(
                title: String(localized: "Unable to Open Mail"),
                subtitle: String(localized: "Email \(Constants.supportEmail) and we will get back to you.")
            )
            return
        }
        UIApplication.shared.open(url)
    }

    /// Creates the user's invite the first time, then hands the link to the share sheet.
    func onInviteFriendPressed() async {
        guard interactor.ensureOnline(or: router) else { return }
        interactor.trackEvent(eventName: "ProfileView_InviteFriend_Press", parameters: nil, type: .analytic)
        await InviteShareFlow(interactor: interactor, router: router).share()
    }

    func onCustomiseAnalyticsPressed() {
        router.showCustomiseAnalyticsView(delegate: CustomiseAnalyticsDelegate())
    }

    func onLegalPressed() {
        router.showLegalView(delegate: LegalDelegate())
    }

    func onMethodsAndSourcesPressed() {
        router.showMethodsAndSourcesView(delegate: MethodsAndSourcesDelegate())
    }

    /// Straight to the system review prompt. The row used to open a "Are you enjoying AIChat?"
    /// modal first and only asked the App Store after a "Yes".
    func onRatingsButtonPressed() {
        interactor.trackEvent(event: Event.ratingsPressed)
        AppStoreRatingsHelper.requestRatingsReview()
    }

    func onFoodLogSettingsPressed() {
        router.showFoodLogSettingsView(delegate: FoodLogSettingsDelegate())
    }

    func onExpenditureSettingsPressed() {
        router.showExpenditureSettingsView(delegate: ExpenditureSettingsDelegate())
    }

    func onNutritionPlanPressed() {
        interactor.trackEvent(eventName: "ProfileView_NutritionPlan_Press", parameters: nil, type: .analytic)
        router.showYourPlanView(delegate: YourPlanDelegate())
    }

    func onAboutPressed() {
        router.showAboutView(delegate: AboutDelegate())
    }

    // MARK: - Account

    /// An anonymous account has no credential behind it, so signing out of one destroys everything
    /// logged against it with no way back in. Those users are offered the upgrade instead.
    var isAnonymousUser: Bool {
        interactor.auth?.isAnonymous == true
    }

    /// How this account signs in, so the person can confirm it.
    var signInMethod: String {
        guard let auth = interactor.auth, !auth.isAnonymous else { return String(localized: "No account") }
        if auth.authProviders.contains(.apple) { return String(localized: "Apple") }
        if auth.authProviders.contains(.google) { return String(localized: "Google") }
        return Format.placeholder
    }

    var email: String? {
        interactor.currentUser?.email
    }

    /// An anonymous account's only route to keeping its data.
    ///
    /// Routes to the existing `AuthView` rather than reimplementing sign-in: `FirebaseAuthService`
    /// already links an Apple or Google credential to the signed-in anonymous user, and
    /// `CoreInteractor.logIn` already handles the migration and cleanup around it, so the upgrade
    /// keeps the account rather than replacing it.
    func onSaveAccountPressed() {
        interactor.trackEvent(event: Event.saveAccountPressed)
        router.showAuthView()
    }

    func onSignOutPressed() {
        interactor.trackEvent(event: Event.signOutStart)

        Task {
            do {
                try await interactor.signOut()
                interactor.trackEvent(event: Event.signOutSuccess)
                router.dismissEnvironment()
                try await Task.sleep(for: .seconds(1))
                router.switchToOnboardingModule()
            } catch {
                router.showAlert(title: String(localized: "Unable to Sign Out"), error: error)
                interactor.trackEvent(event: Event.signOutFail(error: error))
            }
        }
    }

    /// Opens the confirmation screen, which says what deleting does before anything is deleted.
    func onDeleteAccountPressed() {
        interactor.trackEvent(event: Event.deleteAccountStart)
        router.showDeleteAccountView()
    }

    enum Event: LoggableEvent {
        case onAppear
        case onDisappear
        case ratingsPressed
        case signOutStart
        case signOutSuccess
        case signOutFail(error: Error)
        case deleteAccountStart
        case saveAccountPressed

        var eventName: String {
            switch self {
            case .onAppear:                     return "ProfileView_Appear"
            case .onDisappear:                  return "ProfileView_Disappear"
            case .ratingsPressed:               return "ProfileView_Ratings_Pressed"
            case .signOutStart:                 return "Settings_SignOut_Start"
            case .signOutSuccess:               return "Settings_SignOut_Success"
            case .signOutFail:                  return "Settings_SignOut_Fail"
            case .deleteAccountStart:           return "Settings_DeleteAccount_Start"
            case .saveAccountPressed:           return "Settings_SaveAccount_Press"
            }
        }

        var parameters: [String: Any]? {
            switch self {
            case .signOutFail(error: let error):
                return error.eventParameters
            default:
                return nil
            }
        }

        var type: LogType {
            switch self {
            case .signOutFail:
                return .severe
            default:
                return .analytic
            }
        }
    }
}
