//
//  FoodModel+MealItem.swift
//  Compound
//
//  Created by Andrew Coyle on 22/09/2026.
//

import Foundation

extension FoodModel {

    /// The unit a logged amount of this food is counted in. A food is recorded either by mass or
    /// by volume, never both, so there is one answer per food.
    var loggedUnitLabel: String {
        switch measurementMethod {
        case .weight: return "g"
        case .volume: return "ml"
        }
    }

    /// One portion of this food, in `loggedUnitLabel`.
    ///
    /// The food's own stated serving where it has one, and 100 where it has none — that being the
    /// basis its nutrients are recorded against, so a food with no declared portion is logged at
    /// exactly the amount those figures describe. An oil is poured by the spoon, so it starts at one.
    var defaultPortionAmount: Double {
        let declared = measurementMethod == .weight ? portionGramsCalculated : portionMillilitersCalculated
        guard let declared, declared.isFinite, declared > 0 else { return isOil ? ServingUnit.tablespoon.grams : 100 }
        return declared
    }

    /// This food as a meal item at `amount` of `unit`, or of `loggedUnitLabel` when no serving
    /// unit is given — "2 slice" is stored as two of a slice, resolved to its grams.
    ///
    /// Nutrients are stored per 100 g/ml, which is what the scale divides by. Pulled out of
    /// `IngredientAmountPresenter.add(ingredient:onConfirm:)` so the amount screen and the
    /// quick-add path that skips it build the same item from the same food.
    func mealItem(amount: Double, unit: ServingUnit? = nil) -> MealItemModel {
        let base = NutritionScaling.baseAmount(amount, in: unit)
        return MealItemModel(
            itemId: UUID().uuidString,
            sourceType: .ingredient,
            sourceId: ingredientId,
            displayName: name,
            amount: amount,
            unit: unit?.name ?? loggedUnitLabel,
            resolvedGrams: measurementMethod == .weight ? base : nil,
            resolvedMilliliters: measurementMethod == .volume ? base : nil,
            nutrients: nutrients.scaled(by: base / 100.0)
        )
    }
}

extension FoodModel {

    /// One portion as the user thinks of it: the food's named portion where it has one ("1 slice",
    /// "0.5 cup"), otherwise `defaultPortionAmount` of grams or millilitres. The amount screen opens
    /// on it and a never-logged "+" adds it, so the two agree.
    var defaultPortion: (amount: Double, unit: ServingUnit?) {
        if let name = portionNameCalculated, let unit = servingUnits.first(where: { $0.name == name }) {
            return (portionQuantityCalculated ?? 1, unit)
        }
        if isOil, portionMillilitersCalculated == nil { return (1, .tablespoon) }
        return (defaultPortionAmount, nil)
    }

    /// What a picker row's "+" puts on the plate without the amount screen: this food at the
    /// amount and unit it was last logged at, since most foods are eaten in the same quantity each
    /// time, or its default portion if it has never been logged.
    func quickAddItem(lastLoggedIn meals: [MealLogModel]) -> MealItemModel {
        let isThisFood = { (item: MealItemModel) in item.sourceType == .ingredient && item.sourceId == ingredientId }
        guard let last = meals
            .filter({ $0.items.contains(where: isThisFood) })
            .max(by: { $0.date < $1.date })?
            .items.last(where: isThisFood) else {
            return mealItem(amount: defaultPortion.amount, unit: defaultPortion.unit)
        }
        return again(last)
    }
}

extension FoodModel {
    /// A food that an AI named and judged, for the library: its figures per 100 g.
    init?(estimate item: MealItemModel) {
        guard item.isEstimate == true, item.sourceType == .ingredient, item.calories != nil,
              let grams = item.resolvedGrams, grams > 0 else { return nil }
        self.init(ingredientId: item.sourceId, name: item.displayName, nutrients: item.nutrients.scaled(by: 100 / grams))
    }
}

extension Array where Element == MealItemModel {
    /// An AI's foods take the figures of the user's own food of the same name, at the weight the AI judged. One
    /// with no calories has nothing to give, and one counted in milliliters would need a made-up conversion.
    func takingFigures(from foods: [FoodModel], loggedIn meals: [MealLogModel]) -> [MealItemModel] {
        var byName = Dictionary(grouping: foods.filter { $0.measurementMethod == .weight && $0.nutrients[.calories] != nil }) {
            $0.name.foodNameKey
        }
        byName[""] = nil
        return map { item in
            guard let grams = item.resolvedGrams, let same = byName[item.displayName.foodNameKey] else { return item }
            // Of two with the same name, the one eaten last.
            let eaten = same.count == 1 ? nil : meals
                .sorted { $0.date > $1.date }
                .lazy.flatMap(\.items)
                .compactMap { item in same.first { $0.ingredientId == item.sourceId } }
                .first
            let food = eaten ?? same.max { $0.dateModified < $1.dateModified }
            return food?.mealItem(amount: grams).marked(asEstimate: true) ?? item
        }
    }

    /// The foods an AI named that the library doesn't have, by name either, to save with their meal. One that was
    /// logged before was saved then, so it has been deleted since and stays so.
    func newFoods(library: [FoodModel], loggedIn meals: [MealLogModel]) -> [FoodModel] {
        let estimates = compactMap(FoodModel.init(estimate:))
        guard !estimates.isEmpty else { return [] }
        let known = Set(library.map(\.ingredientId)).union(meals.flatMap(\.items).map(\.sourceId))
        let names = Set(library.map(\.name.foodNameKey))
        return estimates.filter { !known.contains($0.ingredientId) && !names.contains($0.name.foodNameKey) }
    }
}

extension String {
    /// What two names of one food have in common: not their case, accents or spaces.
    var foodNameKey: String {
        folding(options: [.caseInsensitive, .diacriticInsensitive], locale: nil)
            .split(whereSeparator: \.isWhitespace)
            .joined(separator: " ")
    }
}

extension RecipeTemplateModel {

    /// This recipe as a meal item of `servings` servings: per serving first, then by how many
    /// were eaten. Scaling the whole recipe by the servings instead logged the entire pot for
    /// every serving. Shared by the amount screen and every quick add, which used to build the
    /// item three ways and log different figures for the same recipe.
    func mealItem(servings: Double) -> MealItemModel {
        MealItemModel(
            itemId: UUID().uuidString,
            sourceType: .recipe,
            sourceId: recipeId,
            displayName: name,
            amount: servings,
            unit: "serving",
            resolvedGrams: nil,
            resolvedMilliliters: nil,
            nutrients: NutritionScaling.nutrients(of: self).scaled(by: NutritionScaling.factor(servings: servings, of: self))
        )
    }

    /// The recipe's "+": the servings last logged, or one.
    func quickAddItem(lastLoggedIn meals: [MealLogModel]) -> MealItemModel {
        let isThisRecipe = { (item: MealItemModel) in item.sourceType == .recipe && item.sourceId == recipeId }
        let last = meals
            .filter { $0.items.contains(where: isThisRecipe) }
            .max { $0.date < $1.date }?
            .items.last(where: isThisRecipe)
        return mealItem(servings: last?.amount ?? 1)
    }
}

/// A food or a recipe, as the search screen's "Recent" lists them together.
enum RecentPick: Identifiable {
    case food(FoodModel)
    case recipe(RecipeTemplateModel)

    var id: String {
        switch self {
        case .food(let food): return "food-\(food.id)"
        case .recipe(let recipe): return "recipe-\(recipe.id)"
        }
    }
}

extension Array where Element == MealLogModel {

    /// The foods and recipes most recently eaten, newest first and each once, as the search
    /// screen's "Recent". By the meals' dates: the collection comes back in storage order, which
    /// this used to take as the order they were eaten. Recipes used to be left out altogether.
    func recentPicks(foods: [FoodModel], recipes: [RecipeTemplateModel], limit: Int = 20) -> [RecentPick] {
        let foodsById = Dictionary(foods.map { ($0.id, $0) }, uniquingKeysWith: { first, _ in first })
        let recipesById = Dictionary(recipes.map { ($0.recipeId, $0) }, uniquingKeysWith: { first, _ in first })
        var seen = Set<String>()
        var result: [RecentPick] = []
        for meal in sorted(by: { $0.date > $1.date }) {
            for item in meal.items.reversed() {
                let pick: RecentPick?
                switch item.sourceType {
                case .ingredient: pick = foodsById[item.sourceId].map(RecentPick.food)
                case .recipe: pick = recipesById[item.sourceId].map(RecentPick.recipe)
                default: pick = nil
                }
                guard let pick, seen.insert(pick.id).inserted else { continue }
                result.append(pick)
                if result.count == limit { return result }
            }
        }
        return result
    }
}
