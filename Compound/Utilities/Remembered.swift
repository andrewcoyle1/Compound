//
//  Remembered.swift
//  Compound
//

import Foundation
import Observation

/// Keeps a figure that is slow to work out until something it was worked out from changes.
///
/// What it depends on is found by Observation, the way a view's is: every observable property the work reads.
/// Changing one forgets the figure, and redraws a screen that showed it. So everything the work reads has to be
/// observable, or in `key`. The day and the time zone are always looked at, since "today" is in most figures.
@Observable
@MainActor
final class Remembered<Value> {

    private struct Key: Equatable {
        let day: Date
        let timeZone: TimeZone
        let other: AnyHashable
    }

    @ObservationIgnored private var kept: (key: Key, value: Value)?
    /// Read by whoever asks for the figure, so that they are told when it is out of date.
    private var revision = 0

    func value(on now: Date, for key: AnyHashable = AnyHashable(0), _ work: () -> Value) -> Value {
        _ = revision
        let calendar = Calendar.current
        let asked = Key(day: calendar.startOfDay(for: now), timeZone: calendar.timeZone, other: key)
        if let kept, kept.key == asked { return kept.value }
        let value = withObservationTracking(work) { [weak self] in
            // Called as the change is made, on the main actor, where every manager lives. A hop to it later
            // would hand out the old figure to whoever asks straight after the change.
            guard let self else { return }
            MainActor.assumeIsolated { self.forget() }
        }
        kept = (asked, value)
        return value
    }

    private func forget() {
        kept = nil
        revision += 1
    }
}

/// The figures that several screens ask for, kept once for all of them.
@MainActor
final class RememberedFigures {
    let expenditure = Remembered<[ExpenditureEstimate]>()
    let foodDays = Remembered<FoodDays>()
    let streak = Remembered<WeeklyStreak>()
    let isGoalReached = Remembered<Bool>()
}
