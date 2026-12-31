//
//  MealTwinCard.swift
//  Compound
//

import SwiftUI

/// "Is this the same meal?" Nothing is taken away until somebody says so.
struct MealTwinCard: View {
    let twin: MealTwin
    let onRemove: () -> Void
    let onHadBoth: () -> Void

    @Environment(\.dynamicTypeSize) private var dynamicTypeSize

    var body: some View {
        VStack(alignment: .leading, spacing: Spacing.m) {
            VStack(alignment: .leading, spacing: Spacing.xxs) {
                Text("The Same Meal Twice?").plateFont(.plateTitle).accessibilityAddTraits(.isHeader)
                Text(twin.kind == .quickAdd ? "A quick add, then the real food." : "The same foods, minutes apart.")
                    .plateFont(.detail)
                    .foregroundStyle(.inkSecondary)
            }
            line(twin.first)
            line(twin.second)
            PlateGrid(columns: dynamicTypeSize.isAccessibilitySize ? 1 : 2) {
                Button("I Had Both", action: onHadBoth).buttonStyle(PickStyle(isPicked: false, isWide: true, isOnCanvas: false))
                Button(twin.kind == .quickAdd ? "Remove the Quick Add" : "Remove One", action: onRemove)
                    .buttonStyle(PickStyle(isPicked: false, isWide: true, isOnCanvas: false))
            }
        }
        .padding(PlateMetrics.padding)
        .plateSurface()
    }

    private func line(_ meal: MealLogModel) -> some View {
        AdaptiveStack(spacing: Spacing.s) {
            VStack(alignment: .leading, spacing: 0) {
                Text(verbatim: meal.items.map(\.displayName).formatted(.list(type: .and, width: .narrow))).plateFont(.detailStrong).lineLimit(2)
                Text(meal.date, format: .dateTime.hour().minute()).plateFont(.note).foregroundStyle(.inkSecondary)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            Text(verbatim: Format.kcal(meal.totalCalories)).plateFont(.detailStrong)
        }
        .accessibilityElement(children: .combine)
    }
}

#Preview {
    let meal = MealLogModel(authorId: "me", dayKey: Date().dayKey, date: .now, items: Array(MealItemModel.mocks.prefix(2)))
    MealTwinCard(twin: MealTwin(first: meal, second: meal, kind: .sameFoods), onRemove: { }, onHadBoth: { })
        .padding(Spacing.l)
        .background(Color.canvas)
}
