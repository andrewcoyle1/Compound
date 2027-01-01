//
//  WhoSeesCard.swift
//  Compound
//

import SwiftUI

/// Says that the workouts are public, and asks who should see them. It goes once answered.
struct WhoSeesCard: View {
    /// True for only the people accepted.
    let onPick: (Bool) -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: Spacing.m) {
            VStack(alignment: .leading, spacing: Spacing.xs) {
                Text("Who Sees Your Workouts?").plateFont(.title).accessibilityAddTraits(.isHeader)
                Text("Right now, anyone on Compound can. You can change this later in Settings.")
                    .plateFont(.detail)
                    .foregroundStyle(.inkSecondary)
            }
            .fixedSize(horizontal: false, vertical: true)
            AdaptiveStack(spacing: Spacing.s) {
                Button("Anyone") { onPick(false) }
                    .accessibilityIdentifier("Social.whoSees.anyone")
                Button("People I Accept") { onPick(true) }
                    .accessibilityIdentifier("Social.whoSees.accepted")
            }
            .buttonStyle(.plateQuiet)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(PlateMetrics.padding)
        .plateSurface()
    }
}

#Preview {
    WhoSeesCard { _ in }
        .padding()
        .background(Color.canvas)
}
