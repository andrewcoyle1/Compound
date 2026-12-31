//
//  MealRemindersCard.swift
//  Compound
//

import SwiftUI

/// Offers the meal reminders on the page itself, so that the question covers nothing.
struct MealRemindersCard: View {
    let onAnswer: (_ accepted: Bool) -> Void

    @Environment(\.dynamicTypeSize) private var dynamicTypeSize

    var body: some View {
        VStack(alignment: .leading, spacing: Spacing.m) {
            VStack(alignment: .leading, spacing: Spacing.xxs) {
                Text("Meal Reminders").plateFont(.plateTitle).accessibilityAddTraits(.isHeader)
                Text("Compound can remind you to log breakfast, lunch and dinner each day. You can change this in Notification Settings.")
                    .plateFont(.detail)
                    .foregroundStyle(.inkSecondary)
            }
            PlateGrid(columns: dynamicTypeSize.isAccessibilitySize ? 1 : 2) {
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
