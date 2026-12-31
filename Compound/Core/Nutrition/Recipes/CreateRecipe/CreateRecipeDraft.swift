//
//  CreateRecipeDraft.swift
//  Compound
//

import Foundation

/// A recipe as it is being put together.
struct CreateRecipeDraft {
    static let mostServings = 50.0

    struct Step: Identifiable {
        let id = UUID()
        var text = ""
    }

    var name = ""
    var servings = 1.0
    var ingredients: [RecipeIngredientModel] = []
    var steps: [Step] = []
    var prepMinutes: Double?
    var cookMinutes: Double?
    /// Grams the finished dish weighs.
    var cookedWeight: Double?
    var link = ""
    /// Picked by hand, in place of the one it gets by itself.
    var picture: FoodPicture?

    init(name: String = "") {
        self.name = name
    }

    var trimmedName: String { name.trimmingCharacters(in: .whitespacesAndNewlines) }
    private var trimmedLink: String { link.trimmingCharacters(in: .whitespacesAndNewlines) }
    private var writtenSteps: [String] {
        steps.map { $0.text.trimmingCharacters(in: .whitespacesAndNewlines) }.filter { !$0.isEmpty }
    }

    /// With nothing in it, a recipe would log as nothing.
    var canSave: Bool { !trimmedName.isEmpty && !ingredients.isEmpty && servings > 0 }

    var isEmpty: Bool {
        trimmedName.isEmpty && ingredients.isEmpty && writtenSteps.isEmpty && trimmedLink.isEmpty
            && prepMinutes == nil && cookMinutes == nil && cookedWeight == nil && picture == nil
    }

    /// The same food twice is once, at both amounts: a recipe's ingredients go by their food's id.
    mutating func add(_ more: [RecipeIngredientModel]) {
        for next in more {
            if let index = ingredients.firstIndex(where: { $0.id == next.id && $0.unit == next.unit }) {
                ingredients[index].amount += next.amount
            } else {
                ingredients.append(next)
            }
        }
    }

    /// The whole pot.
    var nutrients: NutrientMap {
        ingredients.reduce(NutrientMap()) { $0 + Self.nutrients(of: $1) }
    }

    static func nutrients(of ingredient: RecipeIngredientModel) -> NutrientMap {
        ingredient.ingredient.nutrients.scaled(by: NutritionScaling.baseAmount(of: ingredient) / 100)
    }

    /// What it is shown with.
    var shownPicture: RecipePicture { RecipePicture(name: name, ingredients: ingredients, picked: picture) }

    /// What was filled in beyond the ingredients.
    var extras: String? {
        let time = [prepMinutes, cookMinutes].compactMap { $0 }.reduce(0, +)
        let parts = [
            time > 0 ? RecipeTemplateModel.duration(minutes: time) : nil,
            writtenSteps.isEmpty ? nil : String(localized: "\(writtenSteps.count) steps"),
            cookedWeight.map { Format.grams($0) }
        ].compactMap { $0 }
        return parts.isEmpty ? nil : parts.joined(separator: " · ")
    }

    func recipe(authorId: String) -> RecipeTemplateModel? {
        guard canSave else { return nil }
        return RecipeTemplateModel.newRecipeTemplate(
            name: trimmedName,
            authorId: authorId,
            picture: picture?.rawValue,
            ingredients: ingredients,
            servingQuantity: servings,
            totalWeight: cookedWeight.flatMap { $0 > 0 ? $0 : nil },
            preparationSteps: writtenSteps,
            prepTimeMins: prepMinutes.flatMap { $0 > 0 ? $0 : nil },
            cookTimeMins: cookMinutes.flatMap { $0 > 0 ? $0 : nil },
            sourceURL: trimmedLink.isEmpty ? nil : trimmedLink
        )
    }
}
