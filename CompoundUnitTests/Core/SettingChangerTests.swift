//
//  SettingChangerTests.swift
//  CompoundUnitTests
//

import Foundation
import SwiftUI
import Testing
@testable import Compound

@MainActor
struct SettingChangerTests {

    private final class Router: SpyScreenRouter, FindSettingRouter {
        func showCoachSettingsView() { record("coach") }
        func showSettingPageView(delegate: SettingPageDelegate) { record("page \(delegate.page.rawValue)") }
        func showFindSettingView(delegate: FindSettingDelegate) { record("find") }
        func showWhoSeesView() { record("whoSees") }
        func showEditProfileView(delegate: EditProfileDelegate) { record("profile") }
        func showEditUsernameView() { record("username") }
        func showRestTimerSettingsView(delegate: RestTimerSettingsDelegate) { record("rest") }
        func switchToOnboardingModule() { record("onboarding") }
        func showAuthView() { record("auth") }
        func showTakeDataOutView() { record("takeOut") }
        func showYourPermissionView() { record("permission") }
        func showDeleteAccountView() { record("delete") }
        func showWorkoutSettingsView(delegate: WorkoutSettingsDelegate) { record("workout") }
        func showGymProfilesView() { record("gyms") }
        func showFeedbackView(delegate: FeedbackDelegate) { record("feedback") }
        func showAboutView(delegate: AboutDelegate) { record("about") }
        func showIntegrationsView(delegate: IntegrationsDelegate) { record("integrations") }
        func showSiriView(delegate: SiriDelegate) { record("siri") }
        func showLegalView(delegate: LegalDelegate) { record("legal") }
        func showMethodsAndSourcesView(delegate: MethodsAndSourcesDelegate) { record("methods") }
        func showPaywall(isOnboarding: Bool) { record("paywall") }
        func showCustomiseAnalyticsView(delegate: CustomiseAnalyticsDelegate) { record("progress") }
        func showFoodLogSettingsView(delegate: FoodLogSettingsDelegate) { record("food") }
        func showExpenditureSettingsView(delegate: ExpenditureSettingsDelegate) { record("burn") }
        func showTrainingOnlyView() { record("trainingOnly") }
        func showWhatsNewVersionsView() { record("whatsNew") }
        func showUnsentWorkView(delegate: UnsentWorkDelegate) { record("unsent") }
        func showYourPlanView(delegate: YourPlanDelegate) { record("plan") }
        func showShareSheet(items: [Any]) { record("share") }
    }

    private final class Interactor: SpySettingInteractor, FindSettingInteractor {
        var activityNotifications: [ActivityNotificationModel] = []
    }

    private let interactor = Interactor()
    private let router = Router()

    private func makeChanger() -> SettingChanger {
        SettingChanger(interactor: interactor, router: router, locale: Locale(identifier: "en_IE"), settleTime: .milliseconds(1))
    }

    @Test("A Change Shows At Once, Saves Alone, And One Tap Puts It Back")
    func testChange() async {
        let changer = makeChanger()
        changer.set(.restSound, to: .flag(false))
        #expect(changer.value(.restSound) == .flag(false))
        #expect(changer.changed == [.restSound])

        await changer.finishSaving()
        #expect(!interactor.workoutSettings.restTimerPlaySound)
        #expect(interactor.saves == ["workout"])

        changer.putBack(.restSound)
        await changer.finishSaving()
        #expect(interactor.workoutSettings.restTimerPlaySound)
        #expect(changer.changed.isEmpty)
    }

    @Test("Two Settings In One Document Both Stay")
    func testTwoInOneDocument() async {
        let changer = makeChanger()
        changer.set(.restSound, to: .flag(false))
        changer.set(.goesUpFirst, to: .option(ProgressionAdjustmentMode.repsFirst.rawValue))
        await changer.finishSaving()

        #expect(!interactor.workoutSettings.restTimerPlaySound)
        #expect(interactor.workoutSettings.smartProgressionAdjustmentMode == .repsFirst)
    }

    @Test("A Ruler Saves Where It Stops, Not On The Way")
    func testRuler() async {
        let changer = makeChanger()
        for seconds in [195, 210, 225] { changer.set(.rest, to: .rest(RestTimes(heavy: seconds, big: 120, small: 90))) }
        #expect(await TestManagers.eventually { !interactor.saves.isEmpty })
        await changer.finishSaving()

        #expect(interactor.saves == ["workout"])
        #expect(interactor.workoutSettings.restTimes == RestTimes(heavy: 225, big: 120, small: 90))
    }

    @Test("Closing The Screen Saves What The Ruler Was Left On")
    func testSaveNow() async {
        let changer = SettingChanger(interactor: interactor, router: router, settleTime: .seconds(60))
        changer.set(.reminderHour, to: .hour(8))
        changer.saveNow()
        await changer.finishSaving()
        #expect(interactor.privateUserSettings.reminderHour == 8)
    }

    @Test("A Save That Fails Goes Back To What Is Saved")
    func testFailure() async {
        interactor.refuses = true
        let changer = makeChanger()
        changer.set(.brandedFoods, to: .flag(false))
        await changer.finishSaving()

        #expect(changer.value(.brandedFoods) == .flag(true))
        #expect(interactor.trackedEventNames == ["Settings_Change_Fail"])
    }

    @Test("Letting The Coach Read Is Asked On Its Own Screen, And Is Not Something To Put Back")
    func testCoachReads() async {
        let changer = makeChanger()
        changer.set(.coachReads, to: .flag(true))
        #expect(router.shown == ["coach"])
        #expect(changer.value(.coachReads) == .flag(false))

        interactor.privateUserSettings.coachConsent = true
        #expect(changer.changed.isEmpty)
        changer.set(.coachReads, to: .flag(false))
        await changer.finishSaving()
        #expect(interactor.privateUserSettings.coachConsent == false)
    }

    @Test("Notifications Are Asked For When One Is Turned On")
    func testAsks() async {
        interactor.isAuthorised = .notDetermined
        let changer = makeChanger()
        changer.set(.streak, to: .flag(true))
        await changer.finishSaving()
        #expect(interactor.saves == ["asked", "alerts"])
        #expect(interactor.privateUserSettings.isStreakReminderEnabled)
    }

    @Test("Everything Goes Back Together")
    func testPutAllBack() async {
        let changer = makeChanger()
        changer.set(.restSound, to: .flag(false))
        changer.set(.weight, to: .option(WeightUnitPreference.pounds.rawValue))
        changer.set(.likes, to: .flag(false))
        await changer.finishSaving()
        #expect(changer.changed.count == 3)

        changer.putAllBack()
        await changer.finishSaving()
        #expect(changer.changed.isEmpty)
        #expect(interactor.privateUserSettings.isSocialPushEnabled(for: .like))
    }

    // MARK: - Units

    /// All three are written together, so changing one has to carry the other two as they now stand.
    @Test("Changing One Unit Does Not Reset The Others")
    func testUnitsStayTogether() async {
        let changer = makeChanger()
        changer.set(.height, to: .option(LengthUnitPreference.inches.rawValue))
        changer.set(.weight, to: .option(WeightUnitPreference.pounds.rawValue))
        changer.set(.distance, to: .option(DistanceUnitPreference.miles.rawValue))
        await changer.finishSaving()
        #expect(interactor.currentUser?.submittedLengthUnitPreference == .inches)
        #expect(interactor.currentUser?.submittedWeightUnitPreference == .pounds)
        #expect(interactor.currentUser?.submittedDistanceUnitPreference == .miles)

        changer.set(.weight, to: .option(WeightUnitPreference.kilograms.rawValue))
        await changer.finishSaving()
        #expect(interactor.currentUser?.submittedLengthUnitPreference == .inches)
        #expect(interactor.currentUser?.submittedWeightUnitPreference == .kilograms)
        #expect(interactor.currentUser?.submittedDistanceUnitPreference == .miles)
    }

    /// Showing a default over a stored choice would save the default the next time any unit changes.
    @Test("Units Open On What Is Stored, And On The Region Without It")
    func testUnitsOpenOnWhatIsStored() {
        let metric = Locale(identifier: "fr_FR")
        let stored = SettingUnits(user: UserModel(
            userId: "user-1", submittedLengthUnitPreference: .inches,
            submittedWeightUnitPreference: .pounds, submittedDistanceUnitPreference: .kilometers
        ), locale: metric)
        #expect(stored.height == .inches)
        #expect(stored.weight == .pounds)
        #expect(stored.distance == .kilometers)

        // Profiles from before distance had its own choice follow the length one.
        let older = SettingUnits(user: UserModel(userId: "user-1", submittedLengthUnitPreference: .inches), locale: metric)
        #expect(older.distance == .miles)

        #expect(SettingUnits(user: nil, locale: metric).weight == .kilograms)
        #expect(SettingUnits(user: nil, locale: Locale(identifier: "en_US")).weight == .pounds)
    }

    /// Another screen saves the same document while this one is still open behind it.
    @Test("A Change Keeps What Another Screen Saved Meanwhile")
    func testChangedElsewhere() async {
        let changer = makeChanger()
        #expect(changer.changed.isEmpty)
        interactor.nutritionStrategySettings.bmrEquation = .cunningham
        interactor.nutritionStrategySettings.stepInformedUpdates = true

        let isFast = interactor.nutritionStrategySettings.fastCheckIn
        changer.set(.straightToTarget, to: .flag(!isFast))
        await changer.finishSaving()
        #expect(interactor.nutritionStrategySettings.fastCheckIn == !isFast)
        #expect(interactor.nutritionStrategySettings.bmrEquation == .cunningham)
        #expect(interactor.nutritionStrategySettings.stepInformedUpdates)
    }

    @Test("Just Now Shows What We Did And What Friends Did, And Stops It")
    func testJustNow() async {
        let log = JustNowLog(defaults: TestManagers.scratchDefaults("find-just-now"))
        log.add(.beeped, at: .now.addingTimeInterval(-60))
        let presenter = FindSettingPresenter(
            interactor: interactor, router: router, delegate: FindSettingDelegate(words: "loud"), log: log, onPlace: { _ in }
        )
        #expect(presenter.mode == .say)
        #expect(presenter.justNow().map(\.key) == [.restSound])

        presenter.onStopPressed(.restSound)
        await presenter.changer.finishSaving()
        #expect(!interactor.workoutSettings.restTimerPlaySound)
    }
}
