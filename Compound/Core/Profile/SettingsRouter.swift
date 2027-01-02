//
//  SettingsRouter.swift
//  Compound
//
//  Created by Andrew Coyle on 27/11/2025.
//

@MainActor
protocol SettingsRouter: SettingChangerRouter, ShareSheetRouter, YourPlanEntryRouter {
    func switchToOnboardingModule()
    /// For upgrading an anonymous account — the same screen onboarding uses.
    func showAuthView()
    func showDeleteAccountView()
    func showTakeDataOutView()
    func showYourPermissionView()
    func showSettingPageView(delegate: SettingPageDelegate)
    func showFindSettingView(delegate: FindSettingDelegate)
    func showWhoSeesView()
    func showEditProfileView(delegate: EditProfileDelegate)
    func showEditUsernameView()
    func showRestTimerSettingsView(delegate: RestTimerSettingsDelegate)
    func showWorkoutSettingsView(delegate: WorkoutSettingsDelegate)
    func showGymProfilesView()
    func showFeedbackView(delegate: FeedbackDelegate)
    func showAboutView(delegate: AboutDelegate)
    func showIntegrationsView(delegate: IntegrationsDelegate)
    func showSiriView(delegate: SiriDelegate)
    func showLegalView(delegate: LegalDelegate)
    func showMethodsAndSourcesView(delegate: MethodsAndSourcesDelegate)
    func showPaywall(isOnboarding: Bool)
    func showCustomiseAnalyticsView(delegate: CustomiseAnalyticsDelegate)
    func showFoodLogSettingsView(delegate: FoodLogSettingsDelegate)
    func showExpenditureSettingsView(delegate: ExpenditureSettingsDelegate)
    func showTrainingOnlyView()
    func showWhatsNewVersionsView()
    func showUnsentWorkView(delegate: UnsentWorkDelegate)
}

extension CoreRouter: SettingsRouter { }
