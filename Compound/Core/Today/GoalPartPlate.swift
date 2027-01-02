//
//  GoalPartPlate.swift
//  Compound
//

import SwiftUI

/// On Today: how far the trend weight has come, in four plates.
struct GoalPartPlate: View {
    let part: GoalPart
    let detail: String
    let onClose: () -> Void

    private static let plate = CGSize(width: 12, height: 40)

    var body: some View {
        HStack(spacing: 0) {
            HStack(spacing: Spacing.m) {
                HStack(spacing: Spacing.xxs) {
                    ForEach(0...GoalPart.allCases.count, id: \.self) { place in
                        Capsule()
                            .fill(place < part.rawValue ? Color.doneMark : Color.inkTertiary)
                            .frame(width: Self.plate.width, height: Self.plate.height)
                            .popsIn(place < part.rawValue)
                    }
                }
                .accessibilityHidden(true)
                VStack(alignment: .leading, spacing: Spacing.xxs) {
                    Text(verbatim: part.title).plateFont(.plateTitle)
                    Text(verbatim: detail).plateFont(.note).foregroundStyle(.inkSecondary)
                }
                .multilineTextAlignment(.leading)
                Spacer(minLength: 0)
            }
            .padding([.vertical, .leading], PlateMetrics.padding)
            .accessibilityElement(children: .combine)
            .accessibilityIdentifier("Today.goalPart")
            Button(action: onClose) {
                Image(systemName: Symbol.close)
                    .plateFont(.action)
                    .foregroundStyle(.inkSecondary)
                    .frame(minWidth: PlateMetrics.target + Spacing.s, minHeight: PlateMetrics.target + Spacing.s)
                    .contentShape(.rect)
            }
            .buttonStyle(.platePress)
            .accessibilityLabel("Close")
        }
        .frame(maxWidth: .infinity)
        .plateSurface()
    }
}

#Preview {
    VStack(spacing: PlateMetrics.gap) {
        ForEach(GoalPart.allCases, id: \.self) { part in
            GoalPartPlate(part: part, detail: "4 kg of 8 kg, by your trend weight.") { }
        }
    }
    .padding()
    .background(Color.canvas)
}
