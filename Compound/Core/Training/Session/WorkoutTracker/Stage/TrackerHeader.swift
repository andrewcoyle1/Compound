//
//  TrackerHeader.swift
//  Compound
//
//  The top of the workout: the way out, the exercise that is open with the clock, and everything else.
//  The name opens all the exercises.
//

import SwiftUI

struct TrackerHeader: View {
    let name: String
    let imageName: String?
    var exerciseId: String?
    /// "1 of 5 · 6:12".
    let detail: String
    let onMinimize: () -> Void
    let onName: () -> Void
    let onMore: () -> Void

    @Environment(\.dynamicTypeSize) private var dynamicTypeSize

    var body: some View {
        if dynamicTypeSize.isAccessibilitySize {
            VStack(spacing: Spacing.s) {
                HStack {
                    minimize
                    Spacer()
                    more
                }
                nameCard
            }
        } else {
            HStack(spacing: Spacing.s) {
                minimize
                nameCard
                more
            }
        }
    }

    private var minimize: some View {
        Button("Minimize workout", systemImage: Symbol.minimize, action: onMinimize)
            .buttonStyle(.plateRoundOnCanvas)
    }

    private var more: some View {
        Button("Workout options", systemImage: Symbol.more, action: onMore)
            .buttonStyle(.plateRoundOnCanvas)
            .accessibilityIdentifier("WorkoutTracker.more")
    }

    private var nameCard: some View {
        Button(action: onName) {
            HStack(spacing: Spacing.s) {
                if !dynamicTypeSize.isAccessibilitySize {
                    LoggedExerciseArt(imageName: imageName, exerciseId: exerciseId)
                        .frame(width: PlateMetrics.target, height: PlateMetrics.target)
                }
                VStack(alignment: .leading, spacing: 0) {
                    Text(verbatim: name)
                        .plateFont(.plateTitle)
                        .lineLimit(dynamicTypeSize.isAccessibilitySize ? 3 : 1)
                        .minimumScaleFactor(0.8)
                    Text(verbatim: detail)
                        .plateFont(.note)
                        .monospacedDigit()
                        .foregroundStyle(.inkSecondary)
                        .lineLimit(dynamicTypeSize.isAccessibilitySize ? 2 : 1)
                        .minimumScaleFactor(0.8)
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                Image(systemName: Symbol.choose)
                    .plateFont(.note)
                    .foregroundStyle(.inkSecondary)
                    .accessibilityHidden(true)
            }
            .padding(.horizontal, Spacing.m)
            .padding(.vertical, Spacing.xs)
            .frame(minHeight: PlateMetrics.action)
            .plateSurface()
        }
        .buttonStyle(.platePress)
        .accessibilityElement(children: .combine)
        .accessibilityHint("Shows all exercises")
        .accessibilityIdentifier("WorkoutTracker.exerciseName")
    }
}

#Preview("Header") {
    TrackerHeader(name: "T-Bar Row", imageName: nil, detail: "1 of 5 · 6:12", onMinimize: { }, onName: { }, onMore: { })
        .padding()
        .background(Color.canvas)
}
