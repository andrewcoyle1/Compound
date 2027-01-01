//
//  WorkoutTrackerView+TenMinutes.swift
//  Compound
//

import SwiftUI

extension WorkoutTrackerView {

    /// What ten minutes changes, which is nothing, and the way to do the rest.
    @ViewBuilder
    var tenMinutesUp: some View {
        ProgressNote(
            symbol: Symbol.selected,
            title: String(localized: "Your weights stay where they were"),
            detail: String(localized: "The next \(presenter.workoutSession.name) starts like the last whole one."),
            method: .shortWorkout
        )
        .task { await presenter.loadRestOfWorkout() }
        if let rest = presenter.restOfWorkout {
            ChoiceRow(
                title: String(localized: "Feeling better? \(rest.sets) more sets"),
                detail: String(localized: "about \(rest.minutes) min to do all of it"),
                symbol: Symbol.add, isPicked: false
            ) { presenter.onDoTheRestPressed() }
            .accessibilityIdentifier("WorkoutTracker.doTheRest")
        }
    }
}
