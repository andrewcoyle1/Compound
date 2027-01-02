//
//  FeedbackSwitches.swift
//  Compound
//
//  Whether the app may make a sound or a vibration. Kept on this phone, because a phone on a desk and one in a gym
//  bag want different answers. The sound and the tap when a rest ends have their own switches as well.
//

import SwiftUI

struct FeedbackSwitches: Equatable, Sendable {
    var sounds = true
    var vibration = true

    private static let soundsKey = "feedback_sounds"
    private static let vibrationKey = "feedback_vibration"

    init(sounds: Bool = true, vibration: Bool = true) {
        self.sounds = sounds
        self.vibration = vibration
    }

    /// Both are on until somebody turns one off.
    init(keptIn defaults: UserDefaults) {
        sounds = defaults.object(forKey: Self.soundsKey) as? Bool ?? true
        vibration = defaults.object(forKey: Self.vibrationKey) as? Bool ?? true
    }

    func keep(in defaults: UserDefaults) {
        defaults.set(sounds, forKey: Self.soundsKey)
        defaults.set(vibration, forKey: Self.vibrationKey)
    }

    /// What this phone is set to now.
    static var current: FeedbackSwitches { FeedbackSwitches(keptIn: .standard) }
}

// MARK: - Vibration from a view

/// `sensoryFeedback`, silent when Vibration is off in Settings. Use these, never `sensoryFeedback` itself.
extension View {
    func vibrates<Value: Equatable>(_ feedback: SensoryFeedback, trigger: Value) -> some View {
        vibrates(trigger: trigger) { _, _ in feedback }
    }

    func vibrates<Value: Equatable>(
        _ feedback: SensoryFeedback, trigger: Value, condition: @escaping (Value, Value) -> Bool
    ) -> some View {
        vibrates(trigger: trigger) { old, new in condition(old, new) ? feedback : nil }
    }

    func vibrates<Value: Equatable>(trigger: Value, _ feedback: @escaping (Value, Value) -> SensoryFeedback?) -> some View {
        sensoryFeedback(trigger: trigger) { old, new in
            FeedbackSwitches.current.vibration ? feedback(old, new) : nil
        }
    }
}
