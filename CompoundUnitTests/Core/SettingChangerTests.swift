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
        func showDeleteAccountView() { record("delete") }
        func showWorkoutSettingsView(delegate: WorkoutSettingsDelegate) { record("workout") }
        func showGymProfilesView() { record("gyms") }
        func showAboutView(delegate: AboutDelegate) { record("about") }
        func showIntegrationsView(delegate: IntegrationsDelegate) { record("integrations") }
        func showSiriView(delegate: SiriDelegate) { record("siri") }
        func showLegalView(delegate: LegalDelegate) { record("legal") }
        func showMethodsAndSourcesView(delegate: MethodsAndSourcesDelegate) { record("methods") }
        func showPaywall(isOnboarding: Bool) { record("paywall") }
        func showCustomiseAnalyticsView(delegate: CustomiseAnalyticsDelegate) { record("progress") }
        func showFoodLogSettingsView(delegate: FoodLogSettingsDelegate) { record("food") }
        func showExpenditureSettingsView(delegate: ExpenditureSettingsDelegate) { record("burn") }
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
