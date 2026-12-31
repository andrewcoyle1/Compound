//
//  TrainingOnly.swift
//  Compound
//
//  For somebody who is only here to train: nothing about food or weight on Today, in setting up, or in a
//  reminder. Nothing already logged is touched, and the phone keeps the choice.
//

import Foundation

@MainActor
struct TrainingOnly {
    let userId: String
    var defaults: UserDefaults = .standard

    private var key: String { "training_only_\(userId)" }

    var isOn: Bool {
        get { defaults.bool(forKey: key) }
        nonmutating set { defaults.set(newValue, forKey: key) }
    }
}

extension CoreInteractor {

    var isTrainingOnly: Bool { userId.map { TrainingOnly(userId: $0).isOn } ?? false }

    /// The reminders about food and weight go with it, and come back as they were set.
    func setTrainingOnly(_ isOn: Bool) async {
        guard let userId else { return }
        TrainingOnly(userId: userId).isOn = isOn
        if isOn { await pushManager.setReminders([], replacing: [LocalReminder.habitDayId]) }
        try? await scheduleMealReminderNotifications()
        await refreshWeighInReminder()
    }

    /// Asking for a reminder about food or weight turns both on again.
    func endTrainingOnly() {
        guard let userId, isTrainingOnly else { return }
        TrainingOnly(userId: userId).isOn = false
    }
}
