//
//  MealFoodSheets.swift
//  Compound
//
//  One food moved to another meal, the meal made into a recipe, and a food's figures put right.
//

import SwiftUI

/// The top of a sheet that does one thing: what, and to what.
struct SheetHeading: View {
    let title: String
    let detail: String

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            Text(verbatim: title).plateFont(.title).accessibilityAddTraits(.isHeader)
            Text(verbatim: detail).plateFont(.body).foregroundStyle(.inkSecondary)
        }
    }
}

// MARK: - Move

struct MoveFoodSheet: View {
    let presenter: MealDetailPresenter

    var body: some View {
        if let move = presenter.move {
            let target = presenter.moveTarget
            SheetFrame(detents: [.large]) {
                SheetHeading(
                    title: String(localized: "Move \(move.item.displayName)"),
                    detail: String(localized: "\(AmountFigure.text(of: move.item)), \(calories(move)), out of \(move.source.plateTitle)")
                )
                PlateGrid {
                    ForEach(presenter.otherMeals) { meal in
                        place(
                            .meal(meal.mealId),
                            title: meal.plateTitle,
                            detail: meal.date.formatted(date: .omitted, time: .shortened),
                            figure: String(localized: "\(whole(meal.totalCalories)) to \(whole(meal.totalCalories + (move.item.calories ?? 0))) kcal")
                        )
                    }
                    if presenter.canMoveToNewMeal {
                        place(.newMeal, title: String(localized: "A New Meal"), detail: String(localized: "Now"), figure: calories(move))
                    }
                    otherDay(move)
                }
                if case .otherDay(let date) = move.place {
                    DatePicker(
                        "Eaten at",
                        selection: Binding(get: { date }, set: { presenter.onMovePlacePressed(.otherDay($0)) }),
                        displayedComponents: [.date, .hourAndMinute]
                    )
                    .plateFont(.body)
                }
                if let target {
                    Text(verbatim: result(of: move, target: target)).plateFont(.body).foregroundStyle(.inkSecondary)
                }
            }
            .footAction(
                target.map { String(localized: "Move It to \($0.plateTitle)") } ?? String(localized: "Move Food"),
                symbol: Symbol.move,
                isEnabled: target != nil && !presenter.isSaving,
                action: presenter.onMoveConfirmed
            )
        }
    }

    private func otherDay(_ move: FoodMove) -> some View {
        var picked = Calendar.current.date(byAdding: .day, value: -1, to: move.source.date) ?? move.source.date
        if case .otherDay(let date) = move.place { picked = date }
        return place(
            .otherDay(picked),
            title: String(localized: "Another Day"),
            detail: String(localized: "Pick the day"),
            figure: calories(move)
        )
    }

    private func place(_ place: FoodMove.Place, title: String, detail: String, figure: String) -> some View {
        let isPicked = presenter.move?.place == place
        var isThere = false
        if case .meal = place { isThere = true }
        let surface: PlateSurface = isPicked ? .picked : isThere ? .surface : .missing
        return Button { presenter.onMovePlacePressed(place) } label: {
            VStack(alignment: .leading, spacing: 0) {
                Text(verbatim: title).plateFont(.plateTitle)
                Text(verbatim: detail).plateFont(.note).foregroundStyle(surface.softInk)
                Spacer(minLength: Spacing.s)
                Text(verbatim: figure).plateFont(.figureSmall)
            }
            .multilineTextAlignment(.leading)
            .padding(PlateMetrics.padding)
            .frame(maxWidth: .infinity, minHeight: 100, maxHeight: .infinity, alignment: .topLeading)
            .plateSurface(surface)
        }
        .buttonStyle(.platePress)
        .accessibilityElement(children: .combine)
        .accessibilityAddTraits(isPicked ? .isSelected : [])
    }

    private func result(of move: FoodMove, target: MealLogModel) -> String {
        let left = move.left
        let name = move.source.plateTitle
        let first = left.items.isEmpty
            ? String(localized: "Nothing is left in \(name), so it goes.")
            : String(localized: "\(name) goes to \(whole(left.totalCalories)) kcal.")
        return move.keepsDay(target) ? first + " " + String(localized: "Your day stays the same.") : first
    }

    private func calories(_ move: FoodMove) -> String {
        move.item.calories.map { Format.kcal($0) } ?? String(localized: "? kcal")
    }

    private func whole(_ value: Double) -> String { NutrientLine.whole(value) }
}

// MARK: - Recipe

struct MakeRecipeSheet: View {
    @Bindable var presenter: MealDetailPresenter

    @Environment(\.dynamicTypeSize) private var dynamicTypeSize

    var body: some View {
        if let recipe = presenter.recipe {
            SheetFrame(detents: [.large]) {
                SheetHeading(title: String(localized: "Make a Recipe"), detail: String(localized: "From \(presenter.meal.plateTitle)"))
                HStack(spacing: Spacing.s) {
                    Image(systemName: Symbol.edit).foregroundStyle(.inkSecondary).accessibilityHidden(true)
                    TextField("Name", text: name).plateFont(.plateTitle).submitLabel(.done)
                }
                .padding(PlateMetrics.padding)
                .plateSurface()
                servings(recipe.servings)
                PlateGrid(columns: 3) {
                    ForEach(recipe.ingredients) { ingredient in
                        VStack(alignment: .leading, spacing: Spacing.xs) {
                            Text(verbatim: ingredient.name).plateFont(.detailStrong).lineLimit(2)
                            Spacer(minLength: 0)
                            Text(verbatim: amount(of: ingredient)).plateFont(.figureMini)
                        }
                        .padding(PlateMetrics.padding)
                        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
                        .plateSurface()
                        .accessibilityElement(children: .combine)
                    }
                }
                Text("In a serving").plateFont(.detail).foregroundStyle(.inkSecondary)
                NutrientLine(nutrients: NutritionScaling.perServing(recipe.recipe(authorId: "")))
                Label("The logged meal stays as it is.", systemImage: Symbol.info)
                    .plateFont(.body)
                    .foregroundStyle(.inkSecondary)
            }
            .footAction(
                String(localized: "Save the Recipe"),
                symbol: Symbol.selected,
                isEnabled: recipe.canSave && !presenter.isSaving,
                action: presenter.onSaveRecipePressed
            )
        }
    }

    private var name: Binding<String> {
        Binding(get: { presenter.recipe?.name ?? "" }, set: { presenter.recipe?.name = $0 })
    }

    private func servings(_ count: Int) -> some View {
        HStack(spacing: Spacing.s) {
            VStack(alignment: .leading, spacing: 0) {
                Text("It makes").plateFont(.note).foregroundStyle(.inkSecondary)
                Text("\(count) servings").plateFont(.figureSmall)
            }
            Spacer(minLength: 0)
            Button("Fewer", systemImage: Symbol.decrease) { presenter.onServingsPressed(-1) }.disabled(count <= 1)
            Button("More", systemImage: Symbol.add) { presenter.onServingsPressed(1) }.disabled(count >= RecipeDraft.mostServings)
        }
        .buttonStyle(.plateRound)
        .padding(PlateMetrics.padding)
        .plateSurface()
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("Servings")
        .accessibilityValue("\(count) servings")
        .accessibilityAdjustableAction { presenter.onServingsPressed($0 == .increment ? 1 : -1) }
    }

    private func amount(of ingredient: RecipeIngredientModel) -> String {
        let unit = switch ingredient.unit {
        case .grams: "g"
        case .milliliters: "ml"
        case .units: "unit"
        }
        return AmountFigure.text(ingredient.amount, isInParts: ingredient.unit == .units)
            + " " + AmountFigure.unit(unit, count: ingredient.amount)
    }
}

// MARK: - Figures

struct FixFiguresSheet: View {
    let presenter: MealDetailPresenter

    var body: some View {
        if let figures = presenter.figures {
            FoodFiguresSheet(
                title: String(localized: "Fix Its Figures"),
                figures: figures,
                labelNote: presenter.labelNote,
                canSave: figures.hasChanges && !presenter.isSaving,
                onPress: presenter.onFigureTilePressed,
                onType: { presenter.figures?.type($0) },
                onReadLabel: figures.hasLabel ? readLabel : nil,
                onSave: presenter.onSaveFiguresPressed,
                footer: { changes(figures) }
            )
        }
    }

    private var readLabel: (() -> Void)? {
        #if targetEnvironment(macCatalyst)
        return nil
        #else
        return presenter.onReadLabelPressed
        #endif
    }

    @ViewBuilder
    private func changes(_ figures: FoodFigures) -> some View {
        if figures.countedIn != nil {
            Text("Only this meal changes.").plateFont(.body).foregroundStyle(.inkSecondary)
        } else if figures.food == nil {
            Text("This food isn’t yours to change, so only this meal is put right.")
                .plateFont(.body)
                .foregroundStyle(.inkSecondary)
        } else {
            reach(figures.reach)
        }
    }

    private func reach(_ picked: FoodFigures.Reach) -> some View {
        VStack(alignment: .leading, spacing: Spacing.s) {
            Text("Where it changes").plateFont(.note).foregroundStyle(.inkSecondary)
            HStack(spacing: PlateMetrics.gap) {
                ForEach(FoodFigures.Reach.allCases, id: \.self) { reach in
                    Button(reach == .mealToo ? "This Meal Too" : "From Now On") { presenter.onReachPressed(reach) }
                        .buttonStyle(PickStyle(isPicked: picked == reach, isWide: true, isOnCanvas: false))
                        .accessibilityAddTraits(picked == reach ? .isSelected : [])
                }
            }
            Text("Older meals keep what they were logged with.").plateFont(.note).foregroundStyle(.inkSecondary)
        }
        .padding(PlateMetrics.padding)
        .frame(maxWidth: .infinity, alignment: .leading)
        .plateSurface()
    }
}
