//
//  Rings.swift
//  Compound
//

import SwiftUI

/// One value on its way to one target. It sweeps from empty when it is put up, and from the old value
/// when it changes. Put the figure inside it: a ring alone says too little.
struct SweepRing<Content: View>: View {
    let fraction: Double
    var color: Color = .accentColor
    var lineWidth: CGFloat = PlateMetrics.ringStroke
    var index = 0
    @ViewBuilder var content: Content

    @State private var shown = 0.0

    var body: some View {
        content
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .background {
                ZStack {
                    Circle().strokeBorder(.inkQuaternary, lineWidth: lineWidth)
                    Circle()
                        .inset(by: lineWidth / 2)
                        .trim(from: 0, to: min(max(shown, 0), 1))
                        .stroke(color, style: StrokeStyle(lineWidth: lineWidth, lineCap: .round))
                        .rotationEffect(.degrees(-90))
                        // A round cap would draw a dot at nothing.
                        .opacity(shown > 0.001 ? 1 : 0)
                }
                .accessibilityHidden(true)
            }
            .aspectRatio(1, contentMode: .fit)
            .onChange(of: fraction, initial: true) {
                withReducedMotionAnimation(.grow.delay(PlateTiming.delay(index))) { shown = fraction }
            }
    }
}

struct DayRing: Identifiable, Equatable {
    let id: Date
    /// Its first letter, "W".
    let letter: String
    /// How VoiceOver says it: "Wednesday, December 30".
    let spoken: String
    /// What was eaten of the target, as VoiceOver reads it: "1,850 of 2,400 kcal".
    let value: String
    let fraction: Double
}

/// The last seven days, each a ring filled by how far it got. The picked one has a dot under it.
struct DayRings: View {
    let days: [DayRing]
    @Binding var selection: Date
    var color: Color = .calories

    @Namespace private var dots

    var body: some View {
        HStack(spacing: 0) {
            ForEach(Array(days.enumerated()), id: \.element.id) { index, day in
                let isPicked = day.id == selection
                Button { selection = day.id } label: {
                    VStack(spacing: Spacing.xs) {
                        SweepRing(fraction: day.fraction, color: color, lineWidth: PlateMetrics.dayStroke, index: index) {
                            Text(verbatim: day.letter)
                                .plateFont(isPicked ? .noteStrong : .note)
                                .foregroundStyle(isPicked ? Color.inkPrimary : .inkSecondary)
                        }
                        .frame(width: PlateMetrics.dayRing, height: PlateMetrics.dayRing)
                        Circle()
                            .fill(.clear)
                            .frame(width: Spacing.xs + 1, height: Spacing.xs + 1)
                            .overlay {
                                if isPicked { Circle().fill(.inkPrimary).matchedGeometryEffect(id: "picked", in: dots) }
                            }
                    }
                    .frame(maxWidth: .infinity, minHeight: PlateMetrics.target)
                    .contentShape(.rect)
                }
                .buttonStyle(.platePress)
                .accessibilityLabel(Text(verbatim: day.spoken))
                .accessibilityValue(Text(verbatim: day.value))
                .accessibilityAddTraits(isPicked ? .isSelected : [])
                .accessibilityShowsLargeContentViewer { Text(verbatim: day.spoken) }
            }
        }
        // The rings can't grow: seven of them share the width.
        .dynamicTypeSize(...DynamicTypeSize.xLarge)
        .reducedMotionAnimation(.plate, value: selection)
        .sensoryFeedback(.selection, trigger: selection)
    }
}

struct RoundRing: Identifiable, Equatable {
    /// The round's number, from 1. Rounds, never weeks: one ends when its workouts are done.
    let id: Int
    let fraction: Double
}

/// A ring for each round of the plan, to tap through. The picked one is filled.
struct RoundRings: View {
    let rounds: [RoundRing]
    @Binding var selection: Int
    /// "Round 3", for VoiceOver.
    let spoken: (Int) -> String

    var body: some View {
        ScrollView(.horizontal) {
            HStack(spacing: Spacing.m) {
                ForEach(Array(rounds.enumerated()), id: \.element.id) { index, round in
                    let isPicked = round.id == selection
                    Button { selection = round.id } label: {
                        SweepRing(
                            fraction: round.fraction,
                            color: Color.Metric.workouts,
                            lineWidth: PlateMetrics.dayStroke,
                            index: index
                        ) {
                            Text(round.id, format: .number)
                                .plateFont(.figureMini)
                                .foregroundStyle(isPicked ? Color.onAccent : .inkPrimary)
                                .frame(maxWidth: .infinity, maxHeight: .infinity)
                                .background { Circle().fill(.tint).padding(Spacing.xs + 2).opacity(isPicked ? 1 : 0) }
                        }
                        .frame(width: PlateMetrics.target, height: PlateMetrics.target)
                    }
                    .buttonStyle(.platePress)
                    .accessibilityLabel(Text(verbatim: spoken(round.id)))
                    .accessibilityValue(Text(round.fraction, format: .percent.precision(.fractionLength(0))))
                    .accessibilityAddTraits(isPicked ? .isSelected : [])
                }
            }
        }
        .scrollIndicators(.hidden)
        .scrollClipDisabled()
        .scrollBounceBehavior(.basedOnSize, axes: .horizontal)
        .dynamicTypeSize(...DynamicTypeSize.xLarge)
        .reducedMotionAnimation(.plate, value: selection)
        .sensoryFeedback(.selection, trigger: selection)
    }
}

/// Protein, carbs and fat against their targets, always in that order. The name and figures are over
/// each bar, so color is never the only label. `adding` is what is on the plate and not logged yet.
struct MacroBars: View {
    struct Amounts: Equatable {
        var protein: Double = 0
        var carbs: Double = 0
        var fat: Double = 0
    }

    let eaten: Amounts
    let targets: Amounts
    var adding = Amounts()
    /// One under another, for a stage or large text.
    var isStacked = false

    @Environment(\.dynamicTypeSize) private var dynamicTypeSize

    var body: some View {
        let layout = isStacked || dynamicTypeSize.isAccessibilitySize
            ? AnyLayout(VStackLayout(spacing: Spacing.l))
            : AnyLayout(HStackLayout(alignment: .top, spacing: PlateMetrics.padding))
        layout {
            bar("Protein", .protein, \.protein)
            bar("Carbs", .carbs, \.carbs)
            bar("Fat", .fat, \.fat)
        }
    }

    private func bar(_ name: LocalizedStringKey, _ color: Color, _ amount: KeyPath<Amounts, Double>) -> some View {
        let target = targets[keyPath: amount]
        let now = eaten[keyPath: amount]
        let added = adding[keyPath: amount]
        let written = "\((now + added).formatted(.number.precision(.fractionLength(0))))/\(target.formatted(.number.precision(.fractionLength(0))))"
        return VStack(alignment: .leading, spacing: 5) {
            HStack(alignment: .firstTextBaseline, spacing: Spacing.xs) {
                Text(name).plateFont(.noteStrong)
                Spacer(minLength: 0)
                Text(verbatim: isStacked ? "\(written) g" : written)
                    .plateFont(.note)
                    .monospacedDigit()
                    .foregroundStyle(.inkSecondary)
                    .contentTransition(.numericText())
                    .reducedMotionAnimation(.plate, value: written)
            }
            .lineLimit(1)
            .minimumScaleFactor(0.7)
            GrowBar(
                fraction: target > 0 ? now / target : 0,
                adding: target > 0 ? added / target : 0,
                color: color,
                height: PlateMetrics.macroBar
            )
        }
        .accessibilityElement(children: .combine)
    }
}
