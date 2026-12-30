//
//  StartTodayButton.swift
//  Compound
//

import SwiftUI

/// Today's workout from a screen that isn't Training: "Start Pull Day A". With no workout to start, it
/// goes to the tab that has them.
struct StartTodayButton: View {
    let today: TodaysWorkoutCardPresenter

    var body: some View {
        if today.canStart, let name = today.nextWorkoutName ?? today.todaysWorkoutTemplate?.name {
            Button("Start \(name)", systemImage: Symbol.start) { today.onStartPressed() }
                .buttonStyle(.platePrimaryWide)
        } else {
            Button("Go to Training", systemImage: Symbol.workout) { DeepLink.tab(.training).post() }
                .buttonStyle(.platePrimaryWide)
        }
    }
}
