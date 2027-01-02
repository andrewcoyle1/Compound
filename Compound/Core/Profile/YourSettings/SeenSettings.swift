//
//  SeenSettings.swift
//  Compound
//
//  What each setting was when this phone last set or showed it, so that one changed on another device can
//  be pointed out. Kept on this phone.
//

import Foundation

struct SettingElsewhere: Equatable, Identifiable {
    let key: SettingKey
    let now: SettingValue
    let before: SettingValue
    var id: String { key.rawValue }
}

@MainActor
struct SeenSettings {
    let userId: String
    var defaults: UserDefaults = .standard

    private var storageKey: String { "seen_settings_\(userId)" }

    private var kept: [String: String] {
        get { defaults.dictionary(forKey: storageKey) as? [String: String] ?? [:] }
        nonmutating set { defaults.set(newValue, forKey: storageKey) }
    }

    func value(_ key: SettingKey) -> SettingValue? { kept[key.rawValue].flatMap(SettingValue.init(kept:)) }

    func keep(_ value: SettingValue, for key: SettingKey) { kept[key.rawValue] = value.kept }

    /// Those that are no longer what this phone set or showed last. One seen for the first time is only
    /// remembered. One that is back at ours may be a page that hasn't loaded, so it is left alone.
    func elsewhere(now: (SettingKey) -> SettingValue, ours: (SettingKey) -> SettingValue) -> [SettingElsewhere] {
        var kept = self.kept
        var changes: [SettingElsewhere] = []
        // The coach's permission is given on its own screen, and is no setting of ours.
        for key in SettingKey.offered where key != .coachReads && !key.isKeptOnPhone {
            let value = now(key)
            guard let before = kept[key.rawValue].flatMap(SettingValue.init(kept:)) else {
                kept[key.rawValue] = value.kept
                continue
            }
            if before != value, value != ours(key) { changes.append(SettingElsewhere(key: key, now: value, before: before)) }
        }
        self.kept = kept
        return changes
    }
}

extension SettingValue {
    var kept: String {
        switch self {
        case .flag(let isOn): "flag:\(isOn ? 1 : 0)"
        case .option(let raw): "option:\(raw)"
        case .hour(let hour): "hour:\(hour)"
        case .rest(let times): "rest:\(times.heavy),\(times.big),\(times.small)"
        }
    }

    init?(kept: String) {
        let parts = kept.split(separator: ":", maxSplits: 1).map(String.init)
        guard parts.count == 2 else { return nil }
        let numbers = parts[1].split(separator: ",").compactMap { Int($0) }
        switch (parts[0], numbers.count) {
        case ("option", _): self = .option(parts[1])
        case ("flag", 1): self = .flag(numbers[0] == 1)
        case ("hour", 1): self = .hour(numbers[0])
        case ("rest", 3): self = .rest(RestTimes(heavy: numbers[0], big: numbers[1], small: numbers[2]))
        default: return nil
        }
    }
}

/// The settings a save on this phone changes, to be kept once it is written.
@MainActor
struct OwnSettings {
    let seen: SeenSettings
    let values: [(key: SettingKey, value: SettingValue)]

    func keep() {
        for (key, value) in values { seen.keep(value, for: key) }
    }
}

extension CoreInteractor {

    func ownSettings(_ change: (inout SettingValues) -> Void) -> OwnSettings? {
        guard let userId else { return nil }
        let before = SettingValues(
            units: SettingUnits(user: currentUser, locale: .current), workout: workoutSettings, food: foodLogSettings,
            week: nutritionStrategySettings, alerts: privateUserSettings, feedback: feedbackSwitches
        )
        var after = before
        change(&after)
        let changed = SettingKey.allCases.filter { before[$0] != after[$0] }
        return OwnSettings(seen: SeenSettings(userId: userId), values: changed.map { ($0, after[$0]) })
    }

    // MARK: - Whether they opened

    var hasReadSettings: Bool {
        workoutSettingsManager.hasRead && foodLogSettingsManager.hasRead && nutritionStrategySettingsManager.hasRead
            && userManager.hasReadPrivateSettings
    }

    /// A page that isn't stored at all is somebody who never changed anything, which is no fault.
    func hasUnreadableSettings() async -> Bool {
        guard let userId else { return false }
        let pages = [
            (workoutSettingsManager.hasRead, "workout_settings", "workout_settings"),
            (foodLogSettingsManager.hasRead, "food_log_settings", "food_log_settings"),
            (nutritionStrategySettingsManager.hasRead, "nutrition_strategy_settings", "nutrition_strategy_settings"),
            (userManager.hasReadPrivateSettings, "private", PrivateUserSettings.documentId)
        ]
        for (hasRead, collection, id) in pages where !hasRead {
            if await phoneCopyManager.isStored(collection: collection, id: id, userId: userId) { return true }
        }
        return false
    }

    /// Asks again for the ones that didn't open, and gives them a moment to arrive.
    func reloadSettings() async {
        guard let userId else { return }
        if !workoutSettingsManager.hasRead {
            workoutSettingsManager.signOut()
            try? await workoutSettingsManager.signIn(userId: userId, isNewUser: false)
        }
        if !foodLogSettingsManager.hasRead {
            foodLogSettingsManager.signOut()
            try? await foodLogSettingsManager.signIn(userId: userId, isNewUser: false)
        }
        if !nutritionStrategySettingsManager.hasRead {
            nutritionStrategySettingsManager.signOut()
            try? await nutritionStrategySettingsManager.signIn(userId: userId, isNewUser: false)
        }
        if !userManager.hasReadPrivateSettings { try? await userManager.reloadPrivateSettings() }
        try? await Task.sleep(for: .seconds(2))
    }
}
