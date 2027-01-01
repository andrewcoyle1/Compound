//
//  ShortDayPlates.swift
//  Compound
//

import SwiftUI

/// Asks whether yesterday's food was everything, in two buttons. Gray, because the stage above has the orange.
struct ShortDayPlate: View {
    let reading: ShortDayReading
    var isBusy = false
    let onEverything: () -> Void
    let onMissed: () -> Void

    @Environment(\.dynamicTypeSize) private var dynamicTypeSize

    var body: some View {
        VStack(alignment: .leading, spacing: Spacing.m) {
            HStack(alignment: .top, spacing: Spacing.s) {
                VStack(alignment: .leading, spacing: Spacing.xxs) {
                    Text("Was that everything?").plateFont(.plateTitle)
                    Text(verbatim: reading.detail).plateFont(.note).foregroundStyle(.inkSecondary)
                }
                .accessibilityElement(children: .combine)
                Spacer(minLength: 0)
                MethodInfoButton(.shortFoodDay, color: .inkSecondary)
            }
            let layout = dynamicTypeSize.isAccessibilitySize
                ? AnyLayout(VStackLayout(spacing: Spacing.s))
                : AnyLayout(HStackLayout(spacing: Spacing.s))
            layout {
                Button(action: onEverything) { Text("Yes").frame(maxWidth: .infinity) }
                Button(action: onMissed) { Text("I Missed Some").frame(maxWidth: .infinity) }
            }
            .buttonStyle(.plateQuiet)
            .disabled(isBusy)
        }
        .padding(PlateMetrics.padding)
        .frame(maxWidth: .infinity, alignment: .leading)
        .plateSurface()
    }
}

/// What the answer did, and a way back.
struct ShortDayDonePlate: View {
    let title: String
    let detail: String
    var isBusy = false
    /// Nil where there is nothing to take back from here.
    var onUndo: (() -> Void)?

    var body: some View {
        HStack(spacing: Spacing.m) {
            Image(systemName: Symbol.selected)
                .plateFont(.action)
                .foregroundStyle(.inkPrimary)
                .frame(width: ControlSize.thumbnail, height: ControlSize.thumbnail)
                .background(.doneArea, in: .circle)
                .accessibilityHidden(true)
            VStack(alignment: .leading, spacing: Spacing.xxs) {
                Text(verbatim: title).plateFont(.plateTitle)
                Text(verbatim: detail).plateFont(.note).foregroundStyle(.inkSecondary)
            }
            .accessibilityElement(children: .combine)
            Spacer(minLength: 0)
            if let onUndo {
                Button(action: onUndo) {
                    Text("Undo")
                        .plateFont(.action)
                        .frame(minWidth: PlateMetrics.target, minHeight: PlateMetrics.target)
                        .contentShape(.rect)
                }
                .buttonStyle(.platePress)
                .disabled(isBusy)
            }
        }
        .padding(PlateMetrics.padding)
        .frame(maxWidth: .infinity, alignment: .leading)
        .plateSurface()
    }
}

extension ShortDayReading {
    static var mock: ShortDayReading {
        let day = Calendar.current.date(byAdding: .day, value: -1, to: Calendar.current.startOfDay(for: .now)) ?? .now
        return ShortDayReading(
            day: day, kcal: 1_700, missing: [.dinner],
            usualMeal: UsualMeal(
                meal: .dinner,
                figures: DailyMacroTarget(calories: 780, proteinGrams: 46, carbGrams: 82, fatGrams: 28),
                count: 14,
                date: Calendar.current.date(bySettingHour: 19, minute: 0, second: 0, of: day) ?? day,
                foodNames: ["Chicken Breast", "White Rice", "Broccoli"]
            )
        )
    }
}

#Preview {
    VStack(spacing: PlateMetrics.gap) {
        ShortDayPlate(reading: .mock, onEverything: { }, onMissed: { })
        ShortDayDonePlate(title: "Added to yesterday", detail: "2,480 kcal, and it counts") { }
        ShortDayDonePlate(title: "Added to yesterday", detail: "2,310 kcal, and it counts")
    }
    .padding()
    .background(Color.canvas)
}
