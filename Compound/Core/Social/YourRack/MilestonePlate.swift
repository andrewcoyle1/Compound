//
//  MilestonePlate.swift
//  Compound
//

import SwiftUI

/// A milestone as the weight plate it is, or a dashed one while it is still to earn.
struct MilestonePlate: View {
    let milestone: Milestone
    var size: CGFloat = 96
    /// The share of the plate its words may take before they shrink.
    var wordsWidth: CGFloat = 0.62

    private var isLarge: Bool { size > PressedPlate.large }
    /// By its asset's name, so that a shared picture of it is black too.
    private var fill: Color { milestone.kind == .weeks ? .cardAccent : .doneMark }
    private var ink: Color { milestone.kind == .weeks ? .onAccent : .onDone }

    var body: some View {
        ZStack {
            if milestone.isEarned {
                PressedPlate(count: milestone.count, word: milestone.word, fill: fill, ink: ink, size: size, wordsWidth: wordsWidth)
            } else {
                Circle().strokeBorder(.inkTertiary, style: StrokeStyle(lineWidth: PlateMetrics.dash, dash: PlateMetrics.dashPattern))
                VStack(spacing: 0) {
                    Text(verbatim: milestone.count.formatted()).plateFont(isLarge ? .figureHuge : .figureSmall)
                    if isLarge { Text(verbatim: milestone.word).plateFont(.plateTitle) }
                }
                .foregroundStyle(.inkSecondary)
                .lineLimit(1)
                .minimumScaleFactor(0.4)
                .frame(width: size * wordsWidth)
            }
        }
        .frame(width: size, height: size)
        .dynamicTypeSize(...DynamicTypeSize.large)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(Text(verbatim: milestone.title))
        .accessibilityValue(milestone.isEarned ? Text("Earned") : Text("Not yet"))
    }
}

/// A weight plate with a number and a word pressed into it.
struct PressedPlate: View {
    let count: Int
    let word: String
    var fill: Color = .doneMark
    var ink: Color = .onDone
    var size: CGFloat = 96
    /// The share of the plate its words may take before they shrink.
    var wordsWidth: CGFloat = 0.62

    /// From here its words are large too.
    static let large: CGFloat = 190

    var body: some View {
        ZStack {
            Circle().fill(fill)
            Circle().strokeBorder(ink.opacity(0.18), lineWidth: size * 0.02).padding(size * 0.04)
            Circle().strokeBorder(ink.opacity(0.18), lineWidth: size * 0.03).padding(size * 0.2)
            grips
            words
        }
        .frame(width: size, height: size)
        .dynamicTypeSize(...DynamicTypeSize.large)
        .accessibilityElement(children: .combine)
    }

    /// The two slots a hand goes in.
    private var grips: some View {
        ForEach([0.0, 0.5], id: \.self) { start in
            Circle()
                .trim(from: start + 0.21, to: start + 0.29)
                .stroke(ink.opacity(0.3), style: StrokeStyle(lineWidth: size * 0.06, lineCap: .round))
                .padding(size * 0.13)
                .rotationEffect(.degrees(90))
        }
    }

    private var words: some View {
        VStack(spacing: 0) {
            Text(verbatim: count.formatted()).plateFont(size > Self.large ? .figureHuge : .figure)
            Text(verbatim: word).plateFont(size > Self.large ? .plateTitle : .noteStrong)
        }
        .foregroundStyle(ink)
        .lineLimit(1)
        .minimumScaleFactor(0.4)
        .frame(width: size * wordsWidth)
    }
}

/// On the finished workout that earned one.
struct MilestoneEarned: View {
    let milestone: Milestone

    var body: some View {
        HStack(spacing: Spacing.l) {
            MilestonePlate(milestone: milestone).settles(2)
            VStack(alignment: .leading, spacing: Spacing.xxs) {
                Text(verbatim: milestone.title).plateFont(.title)
                Text("It’s on the bar on your profile.").plateFont(.detail).foregroundStyle(.inkSecondary)
            }
        }
        .padding(Spacing.l)
        .frame(maxWidth: .infinity, alignment: .leading)
        .plateSurface()
        .accessibilityElement(children: .combine)
    }
}

#Preview {
    VStack {
        MilestonePlate(milestone: Milestone(kind: .weeks, count: 10, isEarned: true), size: 204)
        MilestonePlate(milestone: Milestone(kind: .workouts, count: 1_000, isEarned: false), size: 204)
        MilestoneEarned(milestone: Milestone(kind: .workouts, count: 100, isEarned: true))
    }
    .padding()
    .background(Color.canvas)
}
