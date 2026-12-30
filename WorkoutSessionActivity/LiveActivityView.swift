//
//  LiveActivityView.swift
//  Compound
//
//  The lock-screen banner (spec: docs/specs/live-activity.md §3): `LiveActivityPhaseContent` for the
//  phase derived from the content state, on black. Its height is fixed at the default text size so it
//  does not jump when a set is logged, and grows only past it.
//

import SwiftUI
import WidgetKit
import AppIntents

#if canImport(ActivityKit) && !targetEnvironment(macCatalyst)
struct LiveActivityView: View {

    @Environment(\.dynamicTypeSize) private var dynamicTypeSize

    let context: ActivityViewContext<WorkoutActivityAttributes>

    var body: some View {
        LiveActivityPhaseContent(
            phase: LiveActivityPhase(state: context.state, now: Date(), isStale: context.isStale),
            state: context.state,
            workoutName: context.attributes.workoutName
        )
        .frame(height: dynamicTypeSize > .large ? nil : LiveActivityLayout.contentHeight)
        .padding(.horizontal, 16)
        // Tighter at larger sizes, where the text needs the room.
        .padding(.vertical, dynamicTypeSize > .large ? 10 : 14)
        .dynamicTypeSize(...LiveActivityLayout.maxDynamicTypeSize)
        .activityBackgroundTint(.black.opacity(0.8))
        .activitySystemActionForegroundColor(.white)
        // A tap opens the tracker, as the Today widget's does.
        .widgetURL(WidgetSnapshotStore.workoutURL)
    }
}

#Preview("Banner", as: .content, using: WorkoutActivityAttributes.preview) {
    WorkoutSessionActivity()
} contentStates: {
    WorkoutActivityAttributes.ContentState.preview(.ready)
    WorkoutActivityAttributes.ContentState.preview(.resting)
    WorkoutActivityAttributes.ContentState.preview(.restOver)
    WorkoutActivityAttributes.ContentState.preview(.allSetsDone)
    WorkoutActivityAttributes.ContentState.preview(.paused)
    WorkoutActivityAttributes.ContentState.preview(.ended)
    WorkoutActivityAttributes.ContentState.preview(.drop)
    WorkoutActivityAttributes.ContentState.preview(.breathing)
}
#endif
