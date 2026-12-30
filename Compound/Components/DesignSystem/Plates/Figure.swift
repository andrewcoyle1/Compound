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

    var body: some View {
        HStack(alignment: .firstTextBaseline, spacing: Spacing.xs) {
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
        .lineLimit(1)
        .minimumScaleFactor(0.6)
        .accessibilityElement(children: .combine)
    }
}
