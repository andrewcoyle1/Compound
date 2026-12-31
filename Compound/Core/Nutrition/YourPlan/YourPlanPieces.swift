//
//  YourPlanPieces.swift
//  Compound
//

import SwiftUI

/// One half of the sum: what you burn, or what is taken off it.
struct SumTerm: View {
    let title: String
    /// The color of what it measures, on a small dot. A guess has a dashed plate instead.
    let color: Color?
    let figure: String
    let detail: String
    var method: MethodInfo?
    var isGuess = false
    let action: (() -> Void)?

    var body: some View {
        face
            .overlay(alignment: .topTrailing) {
                if let method {
                    MethodInfoButton(method, color: .inkSecondary)
                        .frame(width: PlateMetrics.target, height: PlateMetrics.target)
                }
            }
    }

    @ViewBuilder
    private var face: some View {
        if let action {
            Button(action: action) { plate }.buttonStyle(.platePress)
        } else {
            plate.accessibilityElement(children: .combine)
        }
    }

    private var plate: some View {
        VStack(alignment: .leading, spacing: 0) {
            HStack(spacing: Spacing.s) {
                if let color {
                    Circle().fill(color).frame(width: 12, height: 12).accessibilityHidden(true)
                }
                Text(verbatim: title).plateFont(.detailStrong)
            }
            .lineLimit(2)
            .padding(.trailing, method == nil ? 0 : Spacing.xl)
            Spacer(minLength: Spacing.s)
            Figure(figure, font: .figureLarge)
            Text(verbatim: detail)
                .plateFont(.note)
                .foregroundStyle(.inkSecondary)
                .lineLimit(2)
                .minimumScaleFactor(0.8)
        }
        .multilineTextAlignment(.leading)
        .padding(PlateMetrics.padding)
        .frame(maxWidth: .infinity, minHeight: PlateMetrics.height, maxHeight: .infinity, alignment: .topLeading)
        .plateSurface(isGuess ? .missing : .surface)
    }
}

/// Protein, carbs and fat as blocks as wide as their share of the calories, with the grams under each.
struct MacroShare: View {
    let day: DailyMacroTarget
    var height: CGFloat = 34

    @Environment(\.dynamicTypeSize) private var dynamicTypeSize

    var body: some View {
        if dynamicTypeSize.isAccessibilitySize {
            VStack(alignment: .leading, spacing: Spacing.m) { blocks }
        } else {
            ShareLayout(shares: [day.proteinGrams * 4, day.carbGrams * 4, day.fatGrams * 9]) { blocks }
                .reducedMotionAnimation(.plate, value: day)
        }
    }

    @ViewBuilder
    private var blocks: some View {
        block("Protein", day.proteinGrams, .protein)
        block("Carbs", day.carbGrams, .carbs)
        block("Fat", day.fatGrams, .fat)
    }

    private func block(_ name: LocalizedStringKey, _ grams: Double, _ color: Color) -> some View {
        VStack(alignment: .leading, spacing: Spacing.xs) {
            RoundedRectangle(cornerRadius: Radius.l, style: .continuous)
                .fill(color)
                .frame(height: height)
                .accessibilityHidden(true)
            VStack(alignment: .leading, spacing: 0) {
                Figure(grams.formatted(.number.precision(.fractionLength(0))), unit: "g", font: .figureSmall)
                Text(name).plateFont(.note).foregroundStyle(.inkSecondary).lineLimit(1).minimumScaleFactor(0.7)
            }
            .padding(.leading, Spacing.xs)
        }
        .accessibilityElement(children: .combine)
    }
}

/// Side by side, each as wide as its share, and none too narrow for its figure.
private struct ShareLayout: Layout {
    let shares: [Double]
    var gap: CGFloat = 6

    private static let narrowest = 0.18

    private func widths(in width: CGFloat) -> [CGFloat] {
        let total = shares.reduce(0, +)
        let parts = shares.map { max(total > 0 ? $0 / total : 0, Self.narrowest) }
        let room = max(0, width - gap * CGFloat(shares.count - 1))
        let sum = parts.reduce(0, +)
        return parts.map { room * CGFloat($0 / sum) }
    }

    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        let width = proposal.replacingUnspecifiedDimensions(by: CGSize(width: 320, height: 0)).width
        let height = zip(subviews, widths(in: width)).map { $0.sizeThatFits(ProposedViewSize(width: $1, height: nil)).height }.max()
        return CGSize(width: width, height: height ?? 0)
    }

    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        var left = bounds.minX
        for (subview, width) in zip(subviews, widths(in: bounds.width)) {
            subview.place(at: CGPoint(x: left, y: bounds.minY), proposal: ProposedViewSize(width: width, height: bounds.height))
            left += width + gap
        }
    }
}

/// The seven days as bars, small beside a line of words or tall enough to tap.
struct PlanWeekBars: View {
    let days: [DailyMacroTarget]
    let high: Set<Int>
    var height: CGFloat = 220
    /// Nil for the small one, which is only a picture.
    var onDay: ((Int) -> Void)?

    @Environment(\.calendar) private var calendar

    private var most: Double { max(days.map(\.calories).max() ?? 1, 1) }

    var body: some View {
        HStack(alignment: .bottom, spacing: onDay == nil ? Spacing.xs : 6) {
            ForEach(Array(days.enumerated()), id: \.offset) { index, day in
                if let onDay {
                    Button { onDay(index) } label: { tall(index, day) }
                        .buttonStyle(.plain)
                        .accessibilityElement()
                        .accessibilityLabel(Text(verbatim: name(index, calendar.weekdaySymbols)))
                        .accessibilityValue(Text(verbatim: Format.kcal(day.calories)))
                        .accessibilityAddTraits(high.contains(index) ? [.isButton, .isSelected] : .isButton)
                } else {
                    bar(index, day, radius: Radius.s).frame(width: 14)
                }
            }
        }
        .reducedMotionAnimation(.plate, value: days)
        .sensoryFeedback(.selection, trigger: high)
    }

    private func tall(_ index: Int, _ day: DailyMacroTarget) -> some View {
        VStack(spacing: Spacing.xs) {
            Text(verbatim: day.calories.formatted(.number.precision(.fractionLength(0))))
                .plateFont(.noteStrong)
                .lineLimit(1)
                .minimumScaleFactor(0.5)
                .contentTransition(.numericText())
            bar(index, day, radius: Radius.l)
            Text(verbatim: name(index, calendar.veryShortWeekdaySymbols)).plateFont(.noteStrong)
        }
        .frame(maxWidth: .infinity)
        .contentShape(.rect)
    }

    private func bar(_ index: Int, _ day: DailyMacroTarget, radius: CGFloat) -> some View {
        RoundedRectangle(cornerRadius: radius, style: .continuous)
            .fill(high.contains(index) ? Color.doneMark : onDay == nil ? .quietFill : .surface)
            .frame(height: height * day.calories / most)
    }

    /// The plan's week starts on Monday, and the calendar's names on Sunday.
    private func name(_ index: Int, _ symbols: [String]) -> String { symbols[(index + 1) % 7] }
}

/// "Eat 2,450 kcal a day", where the goal is being chosen.
struct EatRow: View {
    let kcal: Int

    var body: some View {
        HStack(alignment: .firstTextBaseline) {
            Text("Eat").plateFont(.title)
            Spacer(minLength: Spacing.s)
            Figure(kcal.formatted(), unit: String(localized: "kcal a day"), font: .figureLarge)
        }
        .padding(.horizontal, Spacing.l)
        .padding(.vertical, Spacing.m)
        .plateSurface()
        .accessibilityElement(children: .combine)
    }
}
