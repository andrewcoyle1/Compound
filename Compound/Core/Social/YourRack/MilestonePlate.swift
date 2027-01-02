//
//  MilestonePlate.swift
//  Compound
//

import SwiftUI

/// A milestone as the weight plate it is, or a dashed one while it is still to earn.
struct MilestonePlate: View {
    let milestone: Milestone
    var size: CGFloat = 96

    private var fill: Color { milestone.kind == .weeks ? .accentColor : .doneMark }
    private var ink: Color { milestone.kind == .weeks ? .onAccent : .onDone }

    var body: some View {
        ZStack {
            if milestone.isEarned {
                PressedPlate(count: milestone.count, word: milestone.word, fill: fill, ink: ink, size: size)
            } else {
                Circle().strokeBorder(.inkTertiary, style: StrokeStyle(lineWidth: PlateMetrics.dash, dash: PlateMetrics.dashPattern))
                Text(verbatim: milestone.count.formatted()).plateFont(.figureSmall).foregroundStyle(.inkSecondary)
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
            Text(verbatim: count.formatted()).plateFont(.figure)
            Text(verbatim: word).plateFont(.noteStrong)
        }
        .foregroundStyle(ink)
        .lineLimit(1)
        .minimumScaleFactor(0.4)
        .frame(width: size * 0.62)
    }
}

/// The plates someone has earned, and the next of each kind.
struct YourRack: View {
    let workouts: Int
    let weeks: Int

    var body: some View {
        VStack(alignment: .leading, spacing: Spacing.m) {
            Text("Your Rack").plateFont(.title).accessibilityAddTraits(.isHeader)
            ForEach(Milestone.Kind.allCases, id: \.self) { kind in
                ScrollView(.horizontal) {
                    HStack(spacing: Spacing.m) {
                        ForEach(Milestone.rack(kind, done: kind == .workouts ? workouts : weeks)) { MilestonePlate(milestone: $0) }
                    }
                }
                .scrollIndicators(.hidden)
                .defaultScrollAnchor(.trailing, for: .initialOffset)
                .defaultScrollAnchor(.leading, for: .alignment)
            }
        }
        .padding(Spacing.l)
        .frame(maxWidth: .infinity, alignment: .leading)
        .plateSurface()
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
                Text("Find it under Your Rack, on your profile.").plateFont(.detail).foregroundStyle(.inkSecondary)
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
        YourRack(workouts: 112, weeks: 11)
        MilestoneEarned(milestone: Milestone(kind: .workouts, count: 100, isEarned: true))
    }
    .padding()
    .background(Color.canvas)
}
