//
//  SoundEffectFile.swift
//  ArchitectureProject
//
//  Created by Nick Sarno on 1/12/25.
//

import Foundation

/// The app's own sounds, in `SupportingFiles/Resources/Sounds`. They are made by `scripts/reward-sounds/make.py`, so
/// change that, not the files.
enum SoundEffectFile: String, Equatable, CaseIterable, Sendable {
    case set1, set2, set3, set4
    case exerciseDone, record, workoutDone, onTheBar, weekDone, milestone
    case meal, targetReached, weighIn, goalPart, cheer
    /// Played when a rest timer runs out, if `WorkoutSettings.restTimerPlaySound` is on.
    case restComplete

    var fileName: String { rawValue.prefix(1).uppercased() + rawValue.dropFirst() + ".flac" }

    /// Nil when the file is missing, which is silence. A test checks that none is.
    var url: URL? {
        Bundle.main.url(forResource: fileName, withExtension: nil)
    }
}
