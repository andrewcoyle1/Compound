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
    /// Its first letter, "W", or its number once that no longer says which it is.
    let letter: String
    /// How VoiceOver says it: "Wednesday, December 30".
    let spoken: String
    /// What was eaten of the target, as VoiceOver reads it: "1,850 of 2,400 kcal".
    let value: String
    let fraction: Double
}

/// One day, in the week strip and in the calendar: a ring filled by how far it got, with a dot under it
/// when it is the picked one.
struct DayRingCell: View {
    let day: DayRing
    let isPicked: Bool
    /// Today, in the calendar, when another day is picked.
    var isStrong = false
    /// Off for a day to come, where an empty ring would look like a day missed.
    var hasRing = true
    var color: Color = .calories
    var index = 0
    let dots: Namespace.ID

    var body: some View {
        VStack(spacing: Spacing.xs) {
            Group {
                if hasRing {
                    SweepRing(fraction: day.fraction, color: color, lineWidth: PlateMetrics.dayStroke, index: index) { letter }
                } else {
                    letter
                }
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

    private var letter: some View {
        Text(verbatim: day.letter)
            .plateFont(isPicked || isStrong ? .noteStrong : .note)
            .foregroundStyle(isPicked || isStrong ? Color.inkPrimary : .inkSecondary)
    }
}

extension View {
    /// How a day's button presses, and what VoiceOver says of it.
    func dayRingButton(_ day: DayRing, isPicked: Bool) -> some View {
        buttonStyle(.platePress)
            .accessibilityLabel(Text(verbatim: day.spoken))
            .accessibilityValue(Text(verbatim: day.value))
            .accessibilityAddTraits(isPicked ? .isSelected : [])
            .accessibilityShowsLargeContentViewer { Text(verbatim: day.spoken) }
    }
}

/// Seven days, each a ring filled by how far it got. The picked one has a dot under it.
struct DayRings: View {
    /// A ring, its dot and the room between them.
    static let height = PlateMetrics.dayRing + 2 * Spacing.xs + 1

    let days: [DayRing]
    @Binding var selection: Date
    var color: Color = .calories

    @Namespace private var dots

    var body: some View {
        HStack(spacing: 0) {
            ForEach(Array(days.enumerated()), id: \.element.id) { index, day in
                let isPicked = day.id == selection
                Button { selection = day.id } label: {
                    DayRingCell(day: day, isPicked: isPicked, color: color, index: index, dots: dots)
                }
                .dayRingButton(day, isPicked: isPicked)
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
        ScrollViewReader { proxy in
            rings.onAppear { proxy.scrollTo(selection) }
        }
    }

    private var rings: some View {
        ScrollView(.horizontal) {
            HStack(spacing: Spacing.m) {
                ForEach(Array(rounds.enumerated()), id: \.element.id) { index, round in
                    let isPicked = round.id == selection
                    Button { selection = round.id } label: {
                        SweepRing(
                            fraction: round.fraction,
                            color: .doneMark,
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

    /// Which of the three there are.
    struct Shown: Equatable {
        var protein = true
        var carbs = true
        var fat = true
    }

    let eaten: Amounts
    let targets: Amounts
    var adding = Amounts()
    var shown = Shown()
    /// One under another, for a stage or large text.
    var isStacked = false

    @Environment(\.dynamicTypeSize) private var dynamicTypeSize

    var body: some View {
        if isStacked || dynamicTypeSize.isAccessibilitySize {
            VStack(spacing: Spacing.l) { bars(.shrinks) }
        } else {
            // A long name, as in Spanish, goes over its figure in all three, so that the bars stay level.
            ViewThatFits(in: .horizontal) {
                HStack(alignment: .top, spacing: PlateMetrics.padding) { bars(.whole) }
                HStack(alignment: .top, spacing: PlateMetrics.padding) { bars(.nameAbove) }
            }
        }
    }

    /// How a bar's name and figure share the room.
    private enum Heading {
        case shrinks, whole, nameAbove
    }

    @ViewBuilder
    private func bars(_ heading: Heading) -> some View {
        // Protein is the one to reach; the others are to stay near.
        if shown.protein { bar("Protein", .protein, \.protein, heading: heading, isToReach: true) }
        if shown.carbs { bar("Carbs", .carbs, \.carbs, heading: heading) }
        if shown.fat { bar("Fat", .fat, \.fat, heading: heading) }
    }

    private func bar(
        _ name: LocalizedStringKey,
        _ color: Color,
        _ amount: KeyPath<Amounts, Double>,
        heading: Heading,
        isToReach: Bool = false
    ) -> some View {
        let target = targets[keyPath: amount]
        let now = eaten[keyPath: amount]
        let added = adding[keyPath: amount]
        let written = "\((now + added).formatted(.number.precision(.fractionLength(0))))/\(target.formatted(.number.precision(.fractionLength(0))))"
        let isReached = isToReach && target > 0 && (now + added).rounded() >= target.rounded()
        return VStack(alignment: .leading, spacing: 5) {
            let layout = heading == .nameAbove
                ? AnyLayout(VStackLayout(alignment: .leading, spacing: 0))
                : AnyLayout(HStackLayout(alignment: .firstTextBaseline, spacing: Spacing.xs))
            layout {
                // Each word and not the row: that would close the gap that puts the figure at the bar's end.
                Text(name).plateFont(.noteStrong).fixedSize(horizontal: heading == .whole, vertical: false)
                if heading != .nameAbove { Spacer(minLength: 0) }
                Text(verbatim: isStacked ? "\(written) g" : written)
                    .plateFont(.note)
                    .monospacedDigit()
                    .foregroundStyle(.inkSecondary)
                    .contentTransition(.numericText())
                    .reducedMotionAnimation(.plate, value: written)
                    .fixedSize(horizontal: heading == .whole, vertical: false)
            }
            .lineLimit(1)
            .minimumScaleFactor(0.7)
            // The check goes at the bar's end: beside the name it left the figure too little room.
            HStack(spacing: Spacing.xs) {
                GrowBar(
                    fraction: target > 0 ? now / target : 0,
                    adding: target > 0 ? added / target : 0,
                    color: color,
                    height: PlateMetrics.macroBar
                )
                if isReached {
                    Image(systemName: Symbol.selected)
                        .plateFont(.noteStrong)
                        .foregroundStyle(Color.success)
                        // Taller than its bar, it would reach the figure above.
                        .dynamicTypeSize(...DynamicTypeSize.large)
                        .frame(height: PlateMetrics.macroBar)
                        .transition(.scale(scale: 0.2).combined(with: .opacity))
                        .accessibilityLabel("Goal met")
                }
            }
        }
        .reducedMotionAnimation(.plate, value: isReached)
        .accessibilityElement(children: .combine)
    }
}
