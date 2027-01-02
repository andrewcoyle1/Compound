//
//  LittleWin.swift
//  Compound
//
//  The moments worth a sound and a vibration, in one table. `docs/specs/swiftui/little-wins.md` says when each one
//  plays and what never does: eating less, hitting calories and a lower weight are not wins here.
//
//  The sounds are made by `scripts/reward-sounds/make.py`, and the taps fall on their notes. Change one with the other.
//

import CoreHaptics
import SwiftfulHaptics

enum LittleWin: Hashable, Sendable {
    /// `inARow` counts the exercise's sets done so far, from 1. Each one sounds a step higher.
    case setLogged(inARow: Int)
    /// The last set of an exercise.
    case exerciseDone
    case record
    /// A rest ran out. The workout's own settings decide whether it sounds or taps.
    case restOver
    case workoutFinished
    /// The workout's plate goes on the week's bar.
    case workoutOnWeek
    /// The plate that fills the week's goal.
    case weekDone
    /// A plate for the rack: a milestone or a finished block.
    case rackPlate
    case challengeFinished
    case mealLogged
    /// Protein or steps. Never calories.
    case targetReached
    case weighIn
    /// A quarter, half or three quarters of the way to a goal weight, up or down.
    case goalPart
    case cheer

    var sound: SoundEffectFile {
        switch self {
        case .setLogged(let count):
            switch count {
            case ...1: .set1
            case 2: .set2
            case 3: .set3
            default: .set4
            }
        case .exerciseDone: .exerciseDone
        case .record: .record
        case .restOver: .restComplete
        case .workoutFinished: .workoutDone
        case .workoutOnWeek: .onTheBar
        case .weekDone: .weekDone
        case .rackPlate, .challengeFinished: .milestone
        case .mealLogged: .meal
        case .targetReached: .targetReached
        case .weighIn: .weighIn
        case .goalPart: .goalPart
        case .cheer: .cheer
        }
    }

    struct Tap: Equatable, Sendable {
        /// Seconds from the start of the sound.
        let time: Double
        /// 0 to 1.
        let strength: Float
    }

    var taps: [Tap] {
        switch self {
        case .setLogged: Self.taps((0, 0.55))
        case .exerciseDone: Self.taps((0, 0.6), (0.13, 0.9))
        case .record: Self.taps((0, 0.5), (0.1, 0.6), (0.2, 0.75), (0.32, 1), (0.44, 0.5))
        case .restOver: Self.taps((0, 0.7), (0.16, 1))
        case .workoutFinished: Self.taps((0, 0.5), (0.14, 0.6), (0.28, 1), (0.46, 0.6))
        case .workoutOnWeek: Self.taps((0.24, 1), (0.3, 0.35))
        case .weekDone: Self.taps((0.24, 1), (0.475, 0.8), (0.66, 0.4), (0.74, 0.5), (0.82, 0.6), (0.92, 0.9))
        case .rackPlate, .challengeFinished: Self.roll
        case .mealLogged: Self.taps((0, 0.25), (0.09, 0.25), (0.18, 0.35))
        case .targetReached: Self.taps((0, 0.35), (0.11, 0.6))
        case .weighIn: Self.taps((0, 0.35))
        case .goalPart: Self.taps((0, 0.4), (0.14, 0.5), (0.28, 0.9))
        case .cheer: Self.taps((0, 0.4), (0.085, 0.55))
        }
    }

    private static func taps(_ taps: (time: Double, strength: Float)...) -> [Tap] {
        taps.map { Tap(time: $0.time, strength: $0.strength) }
    }

    /// A dropped plate touches the floor on alternate edges, faster and lighter, until it lies flat.
    private static let roll: [Tap] = {
        let last = SpinningPlate.touches.count - 1
        return SpinningPlate.touches.enumerated().map { index, time in
            Tap(time: time, strength: index == last ? 1 : 0.75 - 0.05 * Float(index))
        }
    }()

    var haptic: HapticOption {
        .custom(
            events: taps.map { tap in
                CHHapticEvent(
                    eventType: .hapticTransient,
                    parameters: [
                        CHHapticEventParameter(parameterID: .hapticIntensity, value: tap.strength),
                        // A harder tap is a crisper one.
                        CHHapticEventParameter(parameterID: .hapticSharpness, value: 0.3 + 0.4 * tap.strength)
                    ],
                    relativeTime: tap.time
                )
            },
            parameters: []
        )
    }
}

extension GlobalInteractor {
    /// A test double that only records haptics sees a success.
    func celebrate(_ win: LittleWin) { playHaptic(option: .success) }

    func prepareToCelebrate(_ wins: [LittleWin]) { }
}

extension CoreInteractor {
    /// Plays a win's sound and vibration, each only if its switch is on. Nothing waits for it.
    func celebrate(_ win: LittleWin) {
        playHaptic(option: win.haptic)
        guard feedbackSwitches.sounds else { return }
        prepareSoundEffect(sound: win.sound)
        playSoundEffect(sound: win.sound)
    }

    /// Loads what a screen is about to play, so the first one isn't late.
    func prepareToCelebrate(_ wins: [LittleWin]) {
        if feedbackSwitches.vibration, let first = wins.first { prepareHaptic(option: first.haptic) }
        guard feedbackSwitches.sounds else { return }
        for win in wins { prepareSoundEffect(sound: win.sound) }
    }

    var feedbackSwitches: FeedbackSwitches { .current }

    func setFeedbackSwitches(_ switches: FeedbackSwitches) { switches.keep(in: .standard) }
}
