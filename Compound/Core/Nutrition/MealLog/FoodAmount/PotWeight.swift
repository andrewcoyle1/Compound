//
//  PotWeight.swift
//  Compound
//
//  A plate of a recipe, weighed out of the pot it was cooked in. Pure functions.
//

import Foundation

/// How much of a recipe was eaten, and how that is said.
enum RecipeCounting: Hashable, CaseIterable {
    case servings
    case plateWeight
    case all

    var title: String {
        switch self {
        case .servings: String(localized: "Servings")
        case .plateWeight: String(localized: "My Plate’s Weight")
        case .all: String(localized: "All of It")
        }
    }
}

/// The cooked pot's weight says how many servings a plate is. It is for working that out and is stored nowhere:
/// what is logged is the servings.
struct PotWeight {
    let recipe: RecipeTemplateModel
    /// All of it, cooked, in grams.
    let grams: Double

    private var servings: Double { NutritionScaling.servingDivisor(recipe) }

    func servings(onPlate plate: Double) -> Double {
        guard grams > 0, plate > 0 else { return 0 }
        return NutritionScaling.rounded(plate / grams * servings, places: 2)
    }

    func plate(of count: Double) -> Double {
        guard servings > 0 else { return 0 }
        return (count / servings * grams).rounded()
    }

    /// The recipe in grams of the pot, for the ruler. It is logged in servings.
    func item(plate: Double) -> MealItemModel {
        let item = recipe.mealItem(servings: servings(onPlate: plate))
        return MealItemModel(
            itemId: item.itemId,
            sourceType: item.sourceType,
            sourceId: item.sourceId,
            displayName: item.displayName,
            amount: plate,
            unit: "g",
            resolvedGrams: plate,
            nutrients: item.nutrients
        )
    }
}
