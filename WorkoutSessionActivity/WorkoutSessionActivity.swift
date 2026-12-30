//
//  WorkoutSessionActivity.swift
//  WorkoutSessionActivity
//
//  Created by Andrew Coyle on 30/09/2025.
//
//  The Dynamic Island (spec: docs/specs/live-activity.md §5). Every region switches on the
//  same `LiveActivityPhase` the banner uses.
//

import SwiftUI
import WidgetKit
import ActivityKit
import AppIntents

#if canImport(ActivityKit) && !targetEnvironment(macCatalyst)
struct WorkoutSessionActivity: Widget {

    var body: some WidgetConfiguration {
        ActivityConfiguration(for: WorkoutActivityAttributes.self) { context in
            LiveActivityView(context: context)
        } dynamicIsland: { context in
            DynamicIsland {
                DynamicIslandExpandedRegion(.bottom) {
                    expandedContent(context: context)
                }
            } compactLeading: {
                compactLeading(context: context)
            } compactTrailing: {
                compactTrailing(context: context)
            } minimal: {
                minimal(context: context)
            }
            // The same link as the banner: a tap opens the tracker, not wherever the app was left.
            .widgetURL(WidgetSnapshotStore.workoutURL)
            .keylineTint(Color.activityMark)
        }
    }

    private func phase(_ context: ActivityViewContext<WorkoutActivityAttributes>) -> LiveActivityPhase {
        LiveActivityPhase(state: context.state, now: Date(), isStale: context.isStale)
    }

    // MARK: - Expanded

    /// The banner's content for the current phase, minus `.ended`: the island is dismissed when the
    /// workout ends.
    private func expandedContent(context: ActivityViewContext<WorkoutActivityAttributes>) -> some View {
        LiveActivityPhaseContent(
            phase: phase(context),
            state: context.state,
            workoutName: context.attributes.workoutName,
            showsEnded: false
        )
        .fixedSize(horizontal: false, vertical: true)
        .padding(.horizontal, 4)
        // The banner's ceiling: the expanded island has the same 160 pt to fit into.
        .dynamicTypeSize(...LiveActivityLayout.maxDynamicTypeSize)
    }

    // MARK: - Compact and minimal

    private func compactLeading(context: ActivityViewContext<WorkoutActivityAttributes>) -> some View {
        mark(context)
    }

    @ViewBuilder
    private func compactTrailing(context: ActivityViewContext<WorkoutActivityAttributes>) -> some View {
        switch phase(context) {
        case let .ready(target, _):
            compactTargetLabel(target, unit: context.state.weightUnit)
        case let .restOver(next):
            compactTargetLabel(next, unit: context.state.weightUnit)
        case let .resting(until, _, _, _), let .breathing(until, _, _):
            Text(timerInterval: Date()...max(until, Date()), countsDown: true, showsHours: false)
                .compactFigure()
                .foregroundStyle(Color.activityMark)
                .multilineTextAlignment(.trailing)
                .frame(maxWidth: 48, alignment: .trailing)
        case .allSetsDone:
            Text("Done")
                .compactFigure()
                .foregroundStyle(Color.activityMark)
        case .paused, .ended, .unknown:
            EmptyView()
        }
    }

    @ViewBuilder
    private func compactTargetLabel(_ target: LiveActivitySetTarget, unit: LiveActivityWeightUnit) -> some View {
        if let label = target.compactLabel(weightUnit: unit) {
            Text(label)
                .compactFigure()
                .foregroundStyle(.white)
                // The slot has no room for the unit; VoiceOver does.
                .accessibilityLabel(target.label(weightUnit: unit) ?? label)
        }
    }

    private func minimal(context: ActivityViewContext<WorkoutActivityAttributes>) -> some View {
        mark(context)
    }

    /// A dumbbell while there is a set to do, a ring while resting, a check once every set is done.
    @ViewBuilder
    private func mark(_ context: ActivityViewContext<WorkoutActivityAttributes>) -> some View {
        switch phase(context) {
        case let .resting(until, _, _, _), let .breathing(until, _, _):
            RestRing(since: context.state.restStartedAt, until: until)
                .accessibilityLabel("Resting")
        case .allSetsDone, .ended:
            Image(systemName: "checkmark.circle.fill")
                .foregroundStyle(Color.activityMark)
                .accessibilityLabel("Every set done")
        case .paused:
            Image(systemName: "pause.fill")
                .foregroundStyle(Color.activityMark)
                .accessibilityLabel("Paused")
        case .ready, .restOver, .unknown:
            Image(systemName: "dumbbell.fill")
                .foregroundStyle(Color.activityMark)
                .accessibilityLabel(context.state.currentExerciseName.map { Text(verbatim: $0) } ?? Text("Workout"))
        }
    }
}

private extension Text {
    func compactFigure() -> Text {
        font(.system(.subheadline, design: .rounded, weight: .heavy)).monospacedDigit()
    }
}

extension WorkoutActivityAttributes {
    static let preview = WorkoutActivityAttributes(sessionId: "preview", workoutName: "Chest Workout")
}

extension WorkoutActivityAttributes.ContentState {
    /// The phases the banner and island have, one preview state each (spec §2).
    enum PreviewPhase: CaseIterable {
        case ready, resting, restOver, allSetsDone, paused, ended, drop, breathing
    }

    /// Mid-workout on the third set of bench press, then whatever `phase` needs changed.
    static func preview(_ phase: PreviewPhase) -> WorkoutActivityAttributes.ContentState {
        var state = midWorkout
        state.isActive = phase != .paused
        switch phase {
        case .ready, .paused:
            break
        case .resting:
            state.restStartedAt = Date().addingTimeInterval(-44)
            state.restEndsAt = Date().addingTimeInterval(106)
            state.lastLoggedSetId = "set-2"
            state.lastLoggedReps = 8
            state.lastLoggedWeightKg = 100
        case .restOver:
            state.restEndsAt = Date().addingTimeInterval(-5)
        case .allSetsDone:
            state.completedSetsCount = 12
            state.currentExerciseCompletedSetsCount = 4
            state.targetSetId = nil
            state.progress = 1
            state.isAllSetsComplete = true
            state.volumeKg = 5_120
            state.setGroups = [3, 4, 3, 2].map { SetGroup(total: $0, completed: $0) }
        case .drop, .breathing:
            state.planPreview(isDrop: phase == .drop)
        case .ended:
            state.isWorkoutEnded = true
            state.finalDurationSeconds = 52 * 60
            state.finalVolumeKg = 4_250
            state.finalCompletedSetsCount = 12
        }
        return state
    }

    private static var midWorkout: WorkoutActivityAttributes.ContentState {
        WorkoutActivityAttributes.ContentState(
            isActive: true,
            completedSetsCount: 5,
            totalSetsCount: 12,
            currentExerciseName: "Bench Press",
            currentExerciseImageName: "BarbellBenchPress",
            currentExerciseIndex: 1,
            totalExercisesCount: 4,
            currentExerciseCompletedSetsCount: 2,
            currentExerciseTotalSetsCount: 4,
            targetSetId: "set-3",
            targetWeightKg: 100,
            targetReps: 8,
            targetDistanceMeters: nil,
            targetDurationSec: nil,
            restEndsAt: nil,
            progress: 5.0 / 12.0,
            isWorkoutEnded: false,
            finalDurationSeconds: nil,
            finalVolumeKg: nil,
            finalCompletedSetsCount: nil,
            isProcessingIntent: false,
            isAllSetsComplete: false,
            startedAt: Date().addingTimeInterval(-372),
            volumeKg: 2_150,
            setGroups: [SetGroup(total: 3, completed: 3), SetGroup(total: 4, completed: 2), SetGroup(total: 3, completed: 0), SetGroup(total: 2, completed: 0)]
        )
    }

    /// Set plan: drop 1 of 2 to log, or the breath before mini-set 3 of 4.
    private mutating func planPreview(isDrop: Bool) {
        targetKind = isDrop ? .drop : .myo
        targetPiece = SetPiece(index: isDrop ? 2 : 4, count: isDrop ? 3 : 5, isDrop: isDrop)
        if isDrop { targetWeightKg = 80 } else { restEndsAt = Date().addingTimeInterval(15) }
    }
}

#Preview("Island", as: .dynamicIsland(.expanded), using: WorkoutActivityAttributes.preview) {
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
