//
//  MealStage.swift
//  Compound
//

import SwiftUI

/// A logged meal: its foods on a plate that runs off the edge, its figures, and what it leaves of the day.
struct MealStage: View {

    struct Content: Equatable {
        /// "Lunch".
        let title: String
        let calories: String
        let picture: RecipePicture
        let protein: String
        let carbs: String
        let fat: String
        /// "Mostly beef, bread and lentils."
        let foods: String?
        /// What it leaves of the day, or why it counts toward this one.
        let remark: String?
    }

    private enum Metrics {
        static let plate: CGFloat = 272
        static let dish: CGFloat = 200
        static let shortPlate: CGFloat = 186
        /// How far the plate runs off the edge. A dish by itself doesn't.
        static let bleed: CGFloat = 32
        static let height: CGFloat = 256
        /// The largest title that stays clear of the plate.
        static let title: CGFloat = 50
        static let dot: CGFloat = 10
    }

    let content: Content
    /// How often they have had it, when that is worth a tip about the widget.
    var timesForTip: Int?
    var onHowToAddPressed: () -> Void = { }
    let onSeeMealPressed: () -> Void

    @Environment(\.dynamicTypeSize) private var dynamicTypeSize

    var body: some View {
        let isLarge = dynamicTypeSize.isAccessibilitySize
        Stage {
            VStack(alignment: .leading, spacing: PlateMetrics.padding) {
                if isLarge {
                    // The largest words need the whole width, so the plate goes under them.
                    words
                    RecipeArt(picture: content.picture, size: Metrics.shortPlate, isServed: true)
                        .frame(maxWidth: .infinity)
                } else {
                    words
                        .frame(maxWidth: StageMetrics.beside, alignment: .leading)
                        .frame(maxWidth: .infinity, minHeight: Metrics.height, alignment: .topLeading)
                        .background(alignment: isDish ? .trailing : .topTrailing) { plate }
                }
                macros(isLarge: isLarge)
                VStack(alignment: .leading, spacing: Spacing.xxs) {
                    if let foods = content.foods {
                        Text(verbatim: foods)
                            .plateFont(.action)
                            .foregroundStyle(.inkPrimary)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                    if let remark = content.remark { StageMessage(remark) }
                }
            }
        } actions: {
            if let timesForTip {
                VStack(spacing: Spacing.m) {
                    TipPlate(tip: HomeScreenLogTip(times: timesForTip), pointsAt: .middle) { onHowToAddPressed() }
                    seeTheMeal
                }
            } else {
                seeTheMeal
            }
        }
    }

    private var seeTheMeal: some View {
        Button("See the Meal", action: onSeeMealPressed)
            .buttonStyle(.plateQuietWide)
    }

    private var isDish: Bool { content.picture.drawing != nil }

    private var plate: some View {
        RecipeArt(picture: content.picture, size: isDish ? Metrics.dish : Metrics.plate, isServed: true)
            .offset(x: isDish ? 0 : StageMetrics.padding + Metrics.bleed, y: isDish ? 0 : -Spacing.s)
            .entersStage(from: StageMetrics.artTravel)
    }

    private var words: some View {
        VStack(alignment: .leading, spacing: Spacing.m) {
            Text(verbatim: content.title)
                .posterFont(size: StageMetrics.posterSize(content.title, width: StageMetrics.beside, largest: Metrics.title))
                .foregroundStyle(.inkPrimary)
                .lineLimit(1)
                .minimumScaleFactor(0.5)
                .accessibilityAddTraits(.isHeader)
            VStack(alignment: .leading, spacing: 0) {
                Text(verbatim: content.calories)
                    .plateFont(.footFigure)
                    .contentTransition(.numericText())
                    .reducedMotionAnimation(.plate, value: content.calories)
                    .lineLimit(1)
                    .minimumScaleFactor(0.5)
                Text(verbatim: "kcal").plateFont(.plateTitle)
            }
            .foregroundStyle(.inkPrimary)
            .accessibilityElement(children: .combine)
        }
    }

    private func macros(isLarge: Bool) -> some View {
        let layout = isLarge ? AnyLayout(VStackLayout(alignment: .leading, spacing: Spacing.s)) : AnyLayout(HStackLayout(spacing: Spacing.s))
        return layout {
            macro(String(localized: "Protein"), content.protein, .protein)
            macro(String(localized: "Carbs"), content.carbs, .carbs)
            macro(String(localized: "Fat"), content.fat, .fat)
        }
    }

    private func macro(_ name: String, _ grams: String, _ color: Color) -> some View {
        HStack(alignment: .firstTextBaseline, spacing: Spacing.s) {
            Circle()
                .fill(color)
                .frame(width: Metrics.dot, height: Metrics.dot)
            VStack(alignment: .leading, spacing: 0) {
                Text(verbatim: grams)
                    .plateFont(.figureSmall)
                    .foregroundStyle(.inkPrimary)
                Text(verbatim: name)
                    .plateFont(.note)
                    .foregroundStyle(.inkSecondary)
            }
            .lineLimit(1)
            .minimumScaleFactor(0.7)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(Text(verbatim: name))
        .accessibilityValue(Text(verbatim: grams))
    }
}

#Preview("Lunch") {
    StageScreen {
        MealStage(
            content: MealStage.Content(
                title: "Lunch", calories: "1,737", picture: .plate([.steak, .bread, .lentils, .potato, .cheese]),
                protein: "112 g", carbs: "162 g", fat: "71 g",
                foods: "Mostly Braised beef, Crusty bread, and Red lentils.", remark: "Leaves 523 kcal and 30 g of protein."
            )
        ) { }
    } under: { EmptyView() }
}

#Preview("A dish") {
    StageScreen {
        MealStage(
            content: MealStage.Content(
                title: "Breakfast", calories: "410", picture: .dish(.pancakes),
                protein: "12 g", carbs: "60 g", fat: "13 g", foods: "Pancakes.", remark: nil
            )
        ) { }
    } under: { EmptyView() }
}

#Preview("Only calories") {
    StageScreen {
        MealStage(
            content: MealStage.Content(
                title: "Dinner", calories: "700", picture: .plate([]),
                protein: Format.placeholder, carbs: Format.placeholder, fat: Format.placeholder, foods: "Lunch Out.", remark: nil
            )
        ) { }
    } under: { EmptyView() }
}
