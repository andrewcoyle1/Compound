//
//  DatedReading.swift
//  Compound
//

import SwiftUI

/// One figure on a ruler and the day it is for: a weight, or one place on the tape.
struct DatedReading<Unit: Hashable>: View {
    let title: String
    let units: [Unit]
    let unitName: (Unit) -> String
    let scale: RulerScale
    /// The latest one there is, in the unit on show.
    let lastTime: Double?
    let isSaving: Bool
    @Binding var value: Double
    @Binding var unit: Unit
    @Binding var date: Date
    let onClose: () -> Void
    let onSave: () -> Void

    @Environment(\.dynamicTypeSize) private var dynamicTypeSize

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: Spacing.l) {
                ProgressHeadline(
                    figure: figure(value),
                    unit: unitName(unit),
                    side: lastTime.map(figure),
                    sideDetail: lastTime == nil ? nil : String(localized: "last time")
                )
                Ruler(title, value: $value, scale: scale, lastTime: lastTime) { "\(figure($0)) \(unitName(unit))" }
                    // The other unit is another ruler to start on.
                    .id(unit)
                    .padding(.horizontal, -Spacing.l)
                SegmentPills(options: units, selection: $unit, title: unitName)
                day
            }
            .padding(.horizontal, Spacing.l)
            .padding(.vertical, Spacing.s)
        }
        .scrollIndicators(.hidden)
        .scrollBounceBehavior(.basedOnSize)
        .foregroundStyle(.inkPrimary)
        .background(Color.canvas)
        .navigationTitle(Text(verbatim: title))
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItem(placement: .cancellationAction) {
                Button(role: .close, action: onClose)
            }
        }
        .footAction(String(localized: "Save"), symbol: Symbol.selected, isEnabled: !isSaving, action: onSave)
    }

    private var day: some View {
        AdaptiveStack(spacing: Spacing.m) {
            Text("Day").plateFont(.plateTitle).accessibilityHidden(true)
            if !dynamicTypeSize.isAccessibilitySize { Spacer(minLength: 0) }
            DatePicker("Day", selection: $date, in: ...Date(), displayedComponents: [.date])
                .datePickerStyle(.compact)
                .labelsHidden()
        }
        .padding(.horizontal, PlateMetrics.padding)
        .padding(.vertical, Spacing.s)
        .frame(maxWidth: .infinity, alignment: .leading)
        .plateSurface()
    }

    private func figure(_ value: Double) -> String { value.formatted(.number.precision(.fractionLength(1))) }
}

extension RulerScale {
    /// Body weight in pounds, a tenth at a time.
    static let bodyWeightPounds = RulerScale(range: 44...880, step: 0.1, marksPerNumber: 10)

    /// A tape, wide enough for anybody: the marks out of sight cost nothing.
    static func tape(isMetric: Bool) -> RulerScale {
        RulerScale(range: isMetric ? 5...250 : 2...100, step: 0.1, marksPerNumber: 10)
    }
}
