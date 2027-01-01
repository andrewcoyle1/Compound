//
//  MealRemindersCard.swift
//  Compound
//

import SwiftUI

/// Offers the meal reminders on the page itself, so that the question covers nothing.
struct MealRemindersCard: View {
    let onAnswer: (_ accepted: Bool) -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: Spacing.m) {
            VStack(alignment: .leading, spacing: Spacing.xxs) {
                Text("Meal Reminders").plateFont(.plateTitle).accessibilityAddTraits(.isHeader)
                Text("Compound can remind you to log breakfast, lunch and dinner each day. You can change this in Notification Settings.")
                    .plateFont(.detail)
                    .foregroundStyle(.inkSecondary)
            }
            // One above the other: side by side, the Spanish words are cut off.
            VStack(spacing: Spacing.s) {
                Button("Not Now") { onAnswer(false) }
                    .buttonStyle(PickStyle(isPicked: false, isWide: true, isOnCanvas: false))
                Button("Turn On Meal Reminders") { onAnswer(true) }
                    .buttonStyle(PickStyle(isPicked: false, isWide: true, isOnCanvas: false))
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(PlateMetrics.padding)
        .plateSurface()
    }
}

#Preview {
    MealRemindersCard { _ in }
        .padding(Spacing.l)
        .background(Color.canvas)
}
