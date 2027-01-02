//
//  SettingsPresenter+Home.swift
//  Compound
//
//  What stands on each group of Settings, and where each thing goes.
//

import SwiftUI

extension SettingsPresenter {

    /// How many are yours in the first group, how many settings there are in the others.
    var figure: Int {
        group == .yours ? changer.changed.count : SettingKey.all(in: group).count
    }

    var figureDetail: String {
        guard group == .yours else { return group.detail }
        // The coach's permission is asked for on its own screen, so it isn't one of ours.
        let ours = SettingKey.offered.filter { $0 != .coachReads }.count - figure
        return String(localized: "changed by you. \(ours) are ours.")
    }

    var pages: [SettingPage] {
        SettingPage.allCases.filter { page in page.keys.contains { $0.group == group && $0.isOffered } }
    }

    var places: [SettingPlace] {
        SettingPlace.allCases.filter { $0.group == group && isOffered($0) }
    }

    private func isOffered(_ place: SettingPlace) -> Bool {
        switch place {
        case .subscription: showsSubscription
        // Signing an anonymous account out locks it away for good, so it is offered an account instead.
        case .signOut: !isAnonymousUser
        case .keepAccount: isAnonymousUser
        case .startOver: !changer.changed.isEmpty
        default: place.isInApp
        }
    }

    func detail(_ place: SettingPlace) -> String {
        switch place {
        case .subscription: subscriptionStatus
        case .goal: weightGoalStatus
        case .signOut: String(localized: "signed in with \(signInMethod)")
        case .whatsNew: whatsNewDetail ?? place.detail
        default: place.detail
        }
    }

    func onPagePressed(_ page: SettingPage) {
        router.showSettingPageView(delegate: SettingPageDelegate(page: page))
    }

    func onFindPressed(_ words: String?) {
        router.showFindSettingView(delegate: FindSettingDelegate(words: words))
    }

    func onPlacePressed(_ place: SettingPlace) {
        switch place.group {
        case .you, .yours, .people: openAccount(place)
        case .train, .eat: openScreen(place)
        case .app: if place == .whatsNew { router.showWhatsNewVersionsView() } else { openApp(place) }
        }
    }

    private func openAccount(_ place: SettingPlace) {
        switch place {
        case .username: router.showEditUsernameView()
        case .whoSees: router.showWhoSeesView()
        case .invite: Task { await onInviteFriendPressed() }
        case .subscription: onSubscriptionPressed()
        case .keepAccount: onSaveAccountPressed()
        case .permission: router.showYourPermissionView()
        case .takeOut: router.showTakeDataOutView()
        case .signOut: askToSignOut()
        case .delete: onDeleteAccountPressed()
        default: router.showEditProfileView(delegate: EditProfileDelegate())
        }
    }

    private func openScreen(_ place: SettingPlace) {
        switch place {
        case .gyms: onGymProfilesPressed()
        case .restMore: router.showRestTimerSettingsView(delegate: RestTimerSettingsDelegate())
        case .foodLook: onFoodLogSettingsPressed()
        case .plan: onNutritionPlanPressed()
        case .goal: onWeightGoalPressed()
        case .burn: onExpenditureSettingsPressed()
        case .foodOff: router.showTrainingOnlyView()
        default: onWorkoutSettingsPressed()
        }
    }

    private func openApp(_ place: SettingPlace) {
        switch place {
        case .connections: onIntegrationsPressed()
        case .siri: onSiriPressed()
        case .coach: onCoachPressed()
        case .science: onMethodsAndSourcesPressed()
        case .help: onSupportPressed()
        case .rate: onRatingsButtonPressed()
        case .legal: onLegalPressed()
        case .about: onAboutPressed()
        case .startOver: askToPutAllBack()
        default: onCustomiseAnalyticsPressed()
        }
    }

    // MARK: - Asked first

    /// What was logged with no signal goes up only while the account is signed in.
    private func askToSignOut() {
        Task { [self] in
            let unsent = await unsentWork()
            guard unsent.isEmpty else {
                router.showUnsentWorkView(delegate: UnsentWorkDelegate(work: unsent, onSignOut: { [weak self] in self?.onSignOutPressed() }))
                return
            }
            confirmSignOut()
        }
    }

    private func confirmSignOut() {
        let subtitle = isOffline
            ? String(localized: "You're offline, so what you logged since hasn't been sent yet. Sign out once you're back online to be sure it's kept.")
            : String(localized: "Your workouts and food stay in your account.")
        router.showConfirmationDialog(title: String(localized: "Sign out?"), subtitle: subtitle) {
            AnyView(VStack {
                Button("Sign Out", role: .destructive) { self.onSignOutPressed() }
                Button("Cancel", role: .cancel) { }
            })
        }
    }

    private func askToPutAllBack() {
        let count = changer.changed.count
        guard count > 0 else { return }
        router.showConfirmationDialog(
            title: String(localized: "Put \(count) back?"),
            subtitle: String(localized: "Your workouts, food and account stay.")
        ) {
            AnyView(VStack {
                Button("Put Them Back", role: .destructive) { self.changer.putAllBack() }
                Button("Keep Mine", role: .cancel) { }
            })
        }
    }
}

extension SettingChanger {
    /// A page in a few words: "Pounds, Centimeters, Kilometers", "2 on".
    func summary(_ page: SettingPage) -> String {
        let values = page.keys.map { (key: $0, value: value($0)) }
        let texts = values.filter { $0.value != .flag(true) && $0.value != .flag(false) }.map { $0.key.text($0.value) }
        guard texts.isEmpty || page == .reminders else { return texts.joined(separator: ", ") }
        let count = values.filter { $0.value == .flag(true) }.count
        let switches = values.count - texts.count
        if count == switches { return String(localized: "All on") }
        return count == 0 ? String(localized: "All off") : String(localized: "\(count) on")
    }
}
