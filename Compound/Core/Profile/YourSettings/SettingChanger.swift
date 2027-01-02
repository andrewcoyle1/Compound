//
//  SettingChanger.swift
//  Compound
//
//  Changes one setting wherever it is shown: the settings screens, the search and the mini screens all hold
//  one of these. A change shows at once and saves by itself, and only the field that changed is written.
//

import Foundation
import UserNotifications

@MainActor
protocol SettingChangerInteractor: GlobalInteractor {
    var currentUser: UserModel? { get }
    var workoutSettings: WorkoutSettings { get }
    var foodLogSettings: FoodLogSettings { get }
    var nutritionStrategySettings: NutritionStrategySettings { get }
    var privateUserSettings: PrivateUserSettings { get }
    var isAuthorised: UNAuthorizationStatus { get }
    var feedbackSwitches: FeedbackSwitches { get }
    func setFeedbackSwitches(_ switches: FeedbackSwitches)
    func saveWorkoutSettings(_ settings: WorkoutSettings) async throws
    func saveFoodLogSettings(_ settings: FoodLogSettings) async throws
    func saveNutritionStrategySettings(_ settings: NutritionStrategySettings) async throws
    func updateUnitPreferences(length: LengthUnitPreference, weight: WeightUnitPreference, distance: DistanceUnitPreference) async throws
    func updatePrivateUserSettings(_ change: (inout PrivateUserSettings) -> Void) async throws
    func setMealReminders(isEnabled: Bool) async throws
    func requestPushAuthorisation() async throws -> Bool
    func coachSetIsOn(_ isOn: Bool) async throws
    func coachWithdrawConsent() async throws
}

extension CoreInteractor: SettingChangerInteractor { }

@MainActor
protocol SettingChangerRouter: GlobalRouter {
    /// Letting the coach read is asked on the coach's own screen, which says what it reads.
    func showCoachSettingsView()
}

extension CoreRouter: SettingChangerRouter { }

@Observable
@MainActor
final class SettingChanger {
    private let interactor: SettingChangerInteractor
    private let router: SettingChangerRouter
    private let locale: Locale
    private let settleTime: Duration

    /// Changed here and not yet read back from what is saved.
    private var pending: [SettingKey: SettingValue] = [:]
    @ObservationIgnored private var waiting: [SettingKey: Task<Void, Never>] = [:]
    @ObservationIgnored private var saves: [SettingKey: Int] = [:]
    @ObservationIgnored private var lastSave: Task<Void, Never>?

    /// - Parameter settleTime: how long a ruler rests before its value is saved.
    init(
        interactor: SettingChangerInteractor, router: SettingChangerRouter,
        locale: Locale = .current, settleTime: Duration = .milliseconds(500)
    ) {
        self.interactor = interactor
        self.router = router
        self.locale = locale
        self.settleTime = settleTime
    }

    // MARK: - Reading

    private var stored: SettingValues {
        SettingValues(
            units: SettingUnits(user: interactor.currentUser, locale: locale),
            workout: interactor.workoutSettings,
            food: interactor.foodLogSettings,
            week: interactor.nutritionStrategySettings,
            alerts: interactor.privateUserSettings,
            feedback: interactor.feedbackSwitches
        )
    }

    private var ours: SettingValues { .ours(locale: locale) }

    func value(_ key: SettingKey) -> SettingValue { pending[key] ?? stored[key] }

    func ours(_ key: SettingKey) -> SettingValue { ours[key] }

    /// Letting the coach read is a permission, given on its own screen, so it isn't a setting that was
    /// changed and Start Over leaves it alone.
    func isChanged(_ key: SettingKey) -> Bool { key != .coachReads && value(key) != ours(key) }

    var changed: [SettingKey] { SettingKey.offered.filter(isChanged) }

    func text(_ key: SettingKey) -> String { key.text(value(key)) }

    func oursText(_ key: SettingKey) -> String { key.text(ours(key)) }

    func spoken(_ key: SettingKey) -> String { key.spoken(value(key), ours: key == .coachReads ? value(key) : ours(key)) }

    /// iPhone's own switch is off, so nothing we send arrives.
    var isBellOff: Bool { interactor.isAuthorised == .denied }

    // MARK: - Changing

    func set(_ key: SettingKey, to value: SettingValue) {
        guard value != self.value(key) else { return }
        if key == .coachReads, value == .flag(true) {
            router.showCoachSettingsView()
            return
        }
        pending[key] = value
        waiting[key]?.cancel()
        guard value.isDragged else {
            interactor.playHaptic(option: .selection)
            return save(key)
        }
        waiting[key] = Task { [weak self, settleTime] in
            try? await Task.sleep(for: settleTime)
            guard !Task.isCancelled else { return }
            self?.save(key)
        }
    }

    func putBack(_ key: SettingKey) { set(key, to: ours(key)) }

    func putAllBack() {
        for key in changed { putBack(key) }
    }

    /// Saves what a ruler was left on, for a screen that is closing.
    func saveNow() {
        for (key, task) in waiting where pending[key] != nil {
            task.cancel()
            save(key)
        }
    }

    /// What is saved is right again, once nothing of ours is still on its way.
    func onAppear() {
        pending = pending.filter { waiting[$0.key] != nil || (saves[$0.key] ?? 0) > 0 }
    }

    /// Waits for every save to be written, for tests.
    func finishSaving() async { await lastSave?.value }

    // MARK: - Saving

    /// One at a time, so two settings in one document never write over each other.
    private func save(_ key: SettingKey) {
        waiting[key] = nil
        guard let value = pending[key] else { return }
        saves[key, default: 0] += 1
        let previous = lastSave
        lastSave = Task {
            await previous?.value
            do {
                try await write(value, for: key)
                interactor.trackEvent(eventName: "Settings_Change", parameters: ["setting": key.rawValue], type: .analytic)
                if stored[key] == value, pending[key] == value { pending[key] = nil }
            } catch {
                // Only this value is taken back: a newer one is already waiting for its own turn.
                if pending[key] == value { pending[key] = nil }
                interactor.trackEvent(eventName: "Settings_Change_Fail", parameters: error.eventParameters, type: .severe)
                router.showAlert(title: String(localized: "Unable to Save Settings"), error: error)
            }
            saves[key, default: 1] -= 1
        }
    }

    private func write(_ value: SettingValue, for key: SettingKey) async throws {
        var values = stored
        values[key] = value
        guard !key.isKeptOnPhone else { return interactor.setFeedbackSwitches(values.feedback) }
        switch key.group {
        case .you, .yours:
            try await interactor.updateUnitPreferences(length: values.units.height, weight: values.units.weight, distance: values.units.distance)
        case .train:
            try await interactor.saveWorkoutSettings(values.workout)
        case .eat:
            if key == .brandedFoods || key == .openFoodFacts {
                try await interactor.saveFoodLogSettings(values.food)
            } else {
                try await interactor.saveNutritionStrategySettings(values.week)
            }
        case .people, .app:
            try await writeAlert(value, for: key)
        }
    }

    private func writeAlert(_ value: SettingValue, for key: SettingKey) async throws {
        if value == .flag(true), key.isSentByUs { await askForAlerts() }
        switch (key, value) {
        case (.meals, .flag(let isOn)): try await interactor.setMealReminders(isEnabled: isOn)
        case (.coachOn, .flag(let isOn)): try await interactor.coachSetIsOn(isOn)
        case (.coachReads, _): try await interactor.coachWithdrawConsent()
        default:
            try await interactor.updatePrivateUserSettings { settings in
                var values = SettingValues.ours(locale: .current)
                values.alerts = settings
                values[key] = value
                settings = values.alerts
            }
        }
    }

    /// Asked the first time something that needs it is turned on, not before. A no keeps the choice.
    private func askForAlerts() async {
        guard interactor.isAuthorised == .notDetermined else { return }
        _ = try? await interactor.requestPushAuthorisation()
    }
}

private extension SettingValue {
    /// Set on a ruler, which passes many values on its way to one.
    var isDragged: Bool {
        switch self {
        case .hour, .rest: true
        case .flag, .option: false
        }
    }
}

private extension SettingKey {
    /// Arrives as a notification.
    var isSentByUs: Bool { alert != nil || [.streak, .weeklyDigest, .meals].contains(self) }
}
