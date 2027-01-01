//
//  Figure.swift
//  Compound
//

import SwiftUI

/// A figure with its unit, about half its size, on one baseline. Its digits roll when it changes.
struct Figure: View {
    let value: String
    var unit: String?
    var font: PlateFont = .figureLarge
    /// The unit is gray, except on a plate filled with a color.
    var unitColor: Color = .inkSecondary

    init(_ value: String, unit: String? = nil, font: PlateFont = .figureLarge, unitColor: Color = .inkSecondary) {
        self.value = value
        self.unit = unit
        self.font = font
        self.unitColor = unitColor
    }

    @Environment(\.dynamicTypeSize) private var dynamicTypeSize

    var body: some View {
        Group {
            if dynamicTypeSize.isAccessibilitySize {
                // Beside its unit where there is room, else over it.
                ViewThatFits(in: .horizontal) {
                    beside
                    VStack(alignment: .leading, spacing: 0) { words }
                }
            } else {
                beside
            }
        }
        .lineLimit(1)
        .minimumScaleFactor(0.5)
        .accessibilityElement(children: .combine)
    }

    private var beside: some View {
        HStack(alignment: .firstTextBaseline, spacing: Spacing.xs) { words }
    }

    @ViewBuilder
    private var words: some View {
        Text(verbatim: value)
            .plateFont(font)
            .contentTransition(.numericText())
            .reducedMotionAnimation(.plate, value: value)
        if let unit {
            Text(verbatim: unit)
                .plateFont(font.unit)
                .foregroundStyle(unitColor)
        }
    }
}

/// A screen's one figure with its unit, as one piece of text, so that a long one gets smaller as a whole and
/// neither half is cut off.
struct HeadlineFigure: View {
    let value: String
    var unit: String?

    @ScaledMetric(relativeTo: .title2) private var unitSize = PlateFont.hero.unit.size

    var body: some View {
        Text(words)
            .lineLimit(1)
            .minimumScaleFactor(0.4)
            .contentTransition(.numericText())
            .reducedMotionAnimation(.plate, value: value)
    }

    private var words: AttributedString {
        // A dash at a figure's size is a thick black bar.
        let font: PlateFont = value == Format.placeholder ? .footFigure : .hero
        var words = AttributedString(value)
        words.font = .system(size: font.size, weight: font.weight, design: .rounded).monospacedDigit()
        guard let unit else { return words }
        var after = AttributedString("\u{2009}\(unit)")
        after.font = .system(size: unitSize, weight: PlateFont.hero.unit.weight, design: .rounded)
        after.foregroundColor = .inkSecondary
        return words + after
    }
}
