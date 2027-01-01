//
//  FoodStrip.swift
//  Compound
//
//  The meal and each of its foods, across the top while one is open. The first tile is the whole meal.
//

import SwiftUI

struct FoodStrip: View {
    let title: String
    let calories: Double
    let foods: [MealChanges.Food]
    let openId: String?
    let onMeal: () -> Void
    let onFood: (MealChanges.Food) -> Void
    let onAdd: () -> Void

    var body: some View {
        ScrollViewReader { proxy in
            ScrollView(.horizontal) {
                HStack(spacing: Spacing.s) {
                    StripTile(name: title, calories: calories, action: onMeal)
                    Capsule()
                        .fill(.inkTertiary)
                        .frame(width: PlateMetrics.ring, height: PlateMetrics.target)
                        .accessibilityHidden(true)
                    ForEach(foods) { food in
                        StripTile(
                            name: food.item.displayName,
                            calories: food.item.calories,
                            surface: food.isRemoved ? .missing : food.id == openId ? .picked : .surface,
                            isRemoved: food.isRemoved
                        ) { onFood(food) }
                            .accessibilityAddTraits(food.id == openId ? .isSelected : [])
                            .id(food.id)
                    }
                    StripAddButton(action: onAdd)
                }
                .foregroundStyle(.inkPrimary)
            }
            .scrollIndicators(.hidden)
            .scrollClipDisabled()
            .onAppear { proxy.scrollTo(openId, anchor: .center) }
            .onChange(of: openId) { _, id in
                withReducedMotionAnimation(.plate) { proxy.scrollTo(id, anchor: .center) }
            }
        }
        // A tile has room for a name and a figure, and no more.
        .dynamicTypeSize(...DynamicTypeSize.xxLarge)
    }
}

/// One food of a strip: its name and its energy, black while it is open.
struct StripTile: View {
    static let height: CGFloat = 66
    private static let width: CGFloat = 74

    let name: String
    let calories: Double?
    var surface: PlateSurface = .surface
    var isRemoved = false
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            VStack(spacing: 0) {
                Text(verbatim: name).plateFont(.noteStrong).strikethrough(isRemoved)
                if isRemoved {
                    Text("Put Back").plateFont(.noteStrong)
                } else {
                    Text(verbatim: calories.map(NutrientLine.whole) ?? "?")
                        .plateFont(.figureMini)
                        .contentTransition(.numericText())
                }
            }
            .lineLimit(1)
            .padding(.horizontal, Spacing.s)
            .frame(minWidth: Self.width, maxWidth: 2 * Self.width, minHeight: Self.height)
            .plateSurface(surface, radius: PlateMetrics.keyRadius)
        }
        .buttonStyle(.platePress)
        .accessibilityElement(children: .combine)
    }
}

struct StripAddButton: View {
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            Image(systemName: Symbol.add)
                .plateFont(.action)
                .frame(width: PlateMetrics.target)
                .frame(minHeight: StripTile.height)
                .background { DashedOutline(radius: PlateMetrics.keyRadius) }
                .contentShape(.rect)
        }
        .buttonStyle(.platePress)
        .accessibilityLabel("Add Food")
    }
}

/// The dashed space after a meal's foods, for one more.
struct AddFoodTile: View {
    let isCompact: Bool
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            VStack(alignment: .leading, spacing: Spacing.xs) {
                Text("Add Food").plateFont(isCompact ? .detailStrong : .plateTitle)
                Spacer(minLength: 0)
                Image(systemName: Symbol.add).plateFont(.title).accessibilityHidden(true)
            }
            .multilineTextAlignment(.leading)
            .padding(PlateMetrics.padding)
            .frame(maxWidth: .infinity, minHeight: isCompact ? 84 : 100, maxHeight: .infinity, alignment: .topLeading)
            .plateSurface(.missing)
        }
        .buttonStyle(.platePress)
    }
}

/// A food of a logged meal: its name, how much of it and what that came to.
struct LoggedFoodTile: View {
    let food: MealChanges.Food
    /// How much of it was eaten, while only part of the meal is counted.
    var part: MealItemModel?
    let isCompact: Bool
    let action: () -> Void

    var body: some View {
        let item = part ?? food.item
        Button(action: action) {
            VStack(alignment: .leading, spacing: Spacing.xs) {
                Text(verbatim: item.displayName)
                    .plateFont(isCompact ? .detailStrong : .plateTitle)
                    .strikethrough(food.isRemoved)
                    .plateLines(2)
                Spacer(minLength: 0)
                if food.isRemoved {
                    Text("Put Back").plateFont(.detailStrong)
                } else {
                    amounts(item)
                }
            }
            .multilineTextAlignment(.leading)
            .padding(PlateMetrics.padding)
            .frame(maxWidth: .infinity, minHeight: isCompact ? 84 : 100, maxHeight: .infinity, alignment: .topLeading)
            .plateSurface(food.isRemoved ? .missing : .surface)
        }
        .buttonStyle(.platePress)
        .accessibilityElement(children: .combine)
    }

    @ViewBuilder
    private func amounts(_ item: MealItemModel) -> some View {
        let calories = item.calories.map { Format.kcal($0) } ?? String(localized: "? kcal")
        let layout = isCompact
            ? AnyLayout(VStackLayout(alignment: .leading, spacing: 0))
            : AnyLayout(HStackLayout(alignment: .firstTextBaseline, spacing: Spacing.xs))
        layout {
            Text(verbatim: AmountFigure.text(of: item)).plateFont(isCompact ? .figureMini : .figureSmall)
            if !isCompact { Spacer(minLength: 0) }
            Text(verbatim: calories).plateFont(.note).monospacedDigit().foregroundStyle(.inkSecondary)
        }
        .lineLimit(1)
        .minimumScaleFactor(0.7)
        if part != nil {
            Text("of \(AmountFigure.text(of: food.item))").plateFont(.note).foregroundStyle(.inkSecondary)
        } else if food.isAdded {
            Text("not saved yet").plateFont(.note).foregroundStyle(.inkSecondary)
        } else if food.isChanged, let logged = food.logged {
            Text("was \(AmountFigure.text(of: logged))").plateFont(.note).foregroundStyle(.inkSecondary)
        }
    }
}
