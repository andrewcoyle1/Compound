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
    /// False until there is a value somebody gave, which is what Save waits for.
    let isSet: Bool
    let isSaving: Bool
    @Binding var value: Double
    @Binding var unit: Unit
    @Binding var date: Date
    let onClose: () -> Void
    let onSave: () -> Void

    @Environment(\.dynamicTypeSize) private var dynamicTypeSize
    @State private var typing: KeypadEntry?

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: Spacing.l) {
                ProgressHeadline(
                    figure: shown,
                    unit: unitName(unit),
                    side: lastTime.map(figure),
                    sideDetail: lastTime == nil ? nil : String(localized: "last time")
                )
                if let entry = Binding(whileTyping: typed) {
                    Keypad(entry: entry)
                } else {
                    Ruler(title, value: $value, scale: scale, lastTime: lastTime) { "\(figure($0)) \(unitName(unit))" }
                        // The other unit is another ruler to start on.
                        .id(unit)
                        .padding(.horizontal, -Spacing.l)
                    if !isSet {
                        Text("Slide the ruler or type it").plateFont(.detail).foregroundStyle(.inkSecondary)
                    }
                }
                RulerKeypadButton(isTyping: typing != nil, onPress: onTypePressed)
                SegmentPills(options: units, selection: $unit, title: unitName)
                // The keypad needs the room, and its number belongs to the day already picked.
                if typing == nil { day }
            }
            .padding(.horizontal, Spacing.l)
            .padding(.vertical, Spacing.s)
        }
        .scrollIndicators(.hidden)
        .scrollBounceBehavior(.basedOnSize)
        .foregroundStyle(.inkPrimary)
        .background(Color.canvas)
        // What was typed was in the other unit.
        .onChange(of: unit) { typing = nil }
        .navigationTitle(Text(verbatim: title))
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItem(placement: .cancellationAction) {
                Button(role: .close, action: onClose)
            }
        }
        .footAction(String(localized: "Save"), symbol: Symbol.selected, isEnabled: canSave && !isSaving, action: onSave)
    }

    /// What has been typed so far, or the value there is.
    private var shown: String {
        if let typing, !typing.isFresh { return typing.display() }
        return isSet ? figure(value) : "?"
    }

    /// A number half typed, or one the ruler doesn't reach, isn't the value yet.
    private var canSave: Bool {
        guard let typing, !typing.isFresh else { return isSet }
        return scale.range.contains(typing.value)
    }

    private var typed: Binding<KeypadEntry?> {
        Binding(get: { typing }, set: { entry in
            typing = entry
            if let entry, scale.range.contains(entry.value) { value = entry.value }
        })
    }

    private func onTypePressed() {
        withReducedMotionAnimation(.plate) {
            typing = typing == nil ? KeypadEntry(value, fractionDigits: 1, wholeDigits: 3) : nil
        }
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
