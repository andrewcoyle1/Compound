//
//  MealPlate.swift
//  Compound
//

import SwiftUI

/// A logged meal: when it was, what it came to and what was in it. Tapped, it grows into the meal.
struct MealPlate: View {

    /// What Food Log Settings leaves on it.
    struct Shows: Equatable {
        var time = true
        var foods = true
        var calories = true
        var macros = true
    }

    let meal: MealLogModel
    var shows = Shows()
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            VStack(alignment: .leading, spacing: Spacing.s) {
                heading
                if shows.calories {
                    Figure(meal.totalCalories.formatted(.number.precision(.fractionLength(0))), unit: "kcal", font: .figure)
                }
                if shows.macros { macros }
                if shows.foods { foods }
                Spacer(minLength: 0)
            }
            .multilineTextAlignment(.leading)
            .padding(PlateMetrics.padding)
            .frame(maxWidth: .infinity, minHeight: PlateMetrics.height, maxHeight: .infinity, alignment: .topLeading)
            .plateSurface()
        }
        .buttonStyle(.platePress)
        .plateZoomSource(meal.mealId)
    }

    private var heading: some View {
        ViewThatFits(in: .horizontal) {
            HStack(alignment: .firstTextBaseline, spacing: Spacing.xs) {
                name
                Spacer(minLength: Spacing.xs)
                time
            }
            VStack(alignment: .leading, spacing: 0) {
                name
                time
            }
        }
    }

    private var name: some View {
        Text(verbatim: meal.plateTitle).plateFont(.plateTitle)
    }

    @ViewBuilder
    private var time: some View {
        // A day's total from Apple Health has no time of its own.
        if shows.time, !meal.isHealthKitImport {
            Text(meal.date, format: .dateTime.hour().minute())
                .plateFont(.note)
                .foregroundStyle(.inkSecondary)
        }
    }

    @ViewBuilder
    private var macros: some View {
        let shares = MealDay.energyShares(
            protein: meal.totalProteinGrams,
            carbs: meal.totalCarbGrams,
            fat: meal.totalFatGrams
        )
        if shares.count == 3 {
            VStack(alignment: .leading, spacing: Spacing.xs) {
                EnergyBar(shares: shares)
                Text("\(grams(meal.totalProteinGrams)) P · \(grams(meal.totalCarbGrams)) C · \(grams(meal.totalFatGrams)) F")
                    .plateFont(.note)
                    .monospacedDigit()
                    .foregroundStyle(.inkSecondary)
                    .lineLimit(1)
                    .minimumScaleFactor(0.7)
            }
            .accessibilityElement(children: .ignore)
            .accessibilityLabel(
                Text("Protein \(Format.grams(meal.totalProteinGrams)), carbs \(Format.grams(meal.totalCarbGrams)), fat \(Format.grams(meal.totalFatGrams))")
            )
        }
    }

    private var foods: some View {
        let plated = MealDay.foodsOnPlate(meal.items)
        return VStack(alignment: .leading, spacing: Spacing.xxs) {
            ForEach(plated.shown, id: \.itemId) { item in
                HStack(alignment: .firstTextBaseline, spacing: Spacing.xs) {
                    Text(verbatim: item.displayName)
                        .lineLimit(1)
                        .frame(maxWidth: .infinity, alignment: .leading)
                    if shows.calories, let calories = item.calories {
                        Text(calories, format: .number.precision(.fractionLength(0)))
                            .monospacedDigit()
                            .foregroundStyle(.inkSecondary)
                    }
                }
            }
            if plated.more > 0 {
                Text("\(plated.more) more foods").foregroundStyle(.inkSecondary)
            }
        }
        .plateFont(.note)
    }

    private func grams(_ value: Double) -> String {
        value.formatted(.number.precision(.fractionLength(0)))
    }
}

/// Where a meal's energy came from, as one bar in three parts: protein, carbs, fat.
struct EnergyBar: View {
    let shares: [Double]
    var height = PlateMetrics.macroBar

    @State private var isGrown = false

    var body: some View {
        GeometryReader { geometry in
            HStack(spacing: Spacing.xxs) {
                ForEach(Array(zip([Color.protein, .carbs, .fat], shares).enumerated()), id: \.offset) { _, part in
                    Capsule()
                        .fill(part.0)
                        .frame(width: max(0, geometry.size.width - 2 * Spacing.xxs) * part.1)
                }
            }
            .mask(alignment: .leading) {
                Rectangle().frame(width: isGrown ? geometry.size.width : 0)
            }
        }
        .frame(height: height)
        .onAppear {
            withReducedMotionAnimation(.grow) { isGrown = true }
        }
        .accessibilityHidden(true)
    }
}

extension MealLogModel {
    /// A meal is called by its hour; one brought in from Apple Health by where it came from.
    var plateTitle: String {
        isHealthKitImport ? String(localized: "Apple Health") : MealName(at: date).title
    }
}

#Preview {
    let meals = (MealLogModel.previewWeekMealsByDay[Date().dayKey] ?? []).sorted { $0.date < $1.date }
    ScrollView {
        PlateGrid {
            ForEach(meals) { meal in
                MealPlate(meal: meal) { }
            }
        }
        .padding(PlateMetrics.gap)
    }
    .background(.canvas)
}
