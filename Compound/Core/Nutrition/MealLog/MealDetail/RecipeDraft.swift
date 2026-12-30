//
//  RecipeDraft.swift
//  Compound
//
//  A recipe made out of a logged meal. Pure functions.
//

import Foundation

struct RecipeDraft {
    static let mostServings = 50

    var name: String
    var servings = 1
    let ingredients: [RecipeIngredientModel]

    /// Its first two foods name it, until the user does.
    init(items: [MealItemModel], foods: [FoodModel], recipes: [RecipeTemplateModel]) {
        name = items.prefix(2).map(\.displayName).formatted(.list(type: .and))
        ingredients = Self.merged(items.flatMap { Self.ingredients(of: $0, foods: foods, recipes: recipes) })
    }

    var trimmedName: String { name.trimmingCharacters(in: .whitespacesAndNewlines) }
    var canSave: Bool { !trimmedName.isEmpty && !ingredients.isEmpty }

    mutating func addServings(_ count: Int) {
        servings = min(max(1, servings + count), Self.mostServings)
    }

    func recipe(authorId: String) -> RecipeTemplateModel {
        RecipeTemplateModel.newRecipeTemplate(
            name: trimmedName,
            authorId: authorId,
            ingredients: ingredients,
            servingQuantity: Double(servings)
        )
    }

    /// A food as the recipe holds it. One that was a recipe itself comes apart into what it was made of.
    private static func ingredients(
        of item: MealItemModel,
        foods: [FoodModel],
        recipes: [RecipeTemplateModel]
    ) -> [RecipeIngredientModel] {
        if item.sourceType == .recipe, let recipe = recipes.first(where: { $0.recipeId == item.sourceId }), !recipe.ingredients.isEmpty {
            let factor = NutritionScaling.factor(servings: item.amount, of: recipe)
            return recipe.ingredients.map {
                RecipeIngredientModel(ingredient: $0.ingredient, amount: NutritionScaling.rounded($0.amount * factor), unit: $0.unit)
            }
        }
        let food = foods.first { item.sourceType == .ingredient && $0.ingredientId == item.sourceId }
        if let grams = item.resolvedGrams, grams > 0 {
            return [RecipeIngredientModel(ingredient: food ?? snapshot(of: item, base: grams), amount: grams, unit: .grams)]
        }
        if let milliliters = item.resolvedMilliliters, milliliters > 0 {
            let food = food ?? snapshot(of: item, base: milliliters, method: .volume)
            return [RecipeIngredientModel(ingredient: food, amount: milliliters, unit: .milliliters)]
        }
        guard item.amount > 0 else { return [] }
        // A recipe takes one of anything counted as 100 g, so one of it is what the food's figures are for.
        return [RecipeIngredientModel(ingredient: snapshot(of: item, base: item.amount * 100), amount: item.amount, unit: .units)]
    }

    /// A food that isn't in the library, from the figures it was logged with.
    private static func snapshot(of item: MealItemModel, base: Double, method: MeasurementMethod = .weight) -> FoodModel {
        FoodModel(
            // Without a food behind it, its own id keeps it apart from another like it.
            ingredientId: item.sourceType == .ingredient ? item.sourceId : item.itemId,
            name: item.displayName,
            measurementMethod: method,
            nutrients: item.nutrients.scaled(by: 100 / base)
        )
    }

    /// The same food twice is once, at both amounts: a recipe's ingredients go by their food's id.
    private static func merged(_ ingredients: [RecipeIngredientModel]) -> [RecipeIngredientModel] {
        ingredients.reduce(into: []) { merged, next in
            if let index = merged.firstIndex(where: { $0.id == next.id && $0.unit == next.unit }) {
                merged[index].amount += next.amount
            } else {
                merged.append(next)
            }
        }
    }
}
