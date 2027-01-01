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

    /// The recipe being changed, or `nil` for a new one.
    private(set) var original: RecipeTemplateModel?

    init(name: String = "") {
        self.name = name
    }

    init(editing recipe: RecipeTemplateModel) {
        original = recipe
        name = recipe.name
        servings = NutritionScaling.servingDivisor(recipe)
        ingredients = recipe.ingredients
        steps = recipe.preparationSteps.map { Step(text: $0) }
        prepMinutes = recipe.prepTimeMins
        cookMinutes = recipe.cookTimeMins
        cookedWeight = recipe.totalWeight
        link = recipe.sourceURL ?? ""
        picture = recipe.picture.flatMap(FoodPicture.init(rawValue:))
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

    /// Whether saving would change nothing.
    func isSame(as other: CreateRecipeDraft) -> Bool {
        trimmedName == other.trimmedName && trimmedLink == other.trimmedLink && writtenSteps == other.writtenSteps
            && servings == other.servings && picture == other.picture
            && prepMinutes == other.prepMinutes && cookMinutes == other.cookMinutes && cookedWeight == other.cookedWeight
            && ingredients.count == other.ingredients.count
            && zip(ingredients, other.ingredients).allSatisfy { $0.id == $1.id && $0.amount == $1.amount && $0.unit == $1.unit }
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
        if let original { return changed(original) }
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

    /// What the page doesn't show stays as it was stored.
    fileprivate func changed(_ recipe: RecipeTemplateModel) -> RecipeTemplateModel {
        // A drawing from a newer version isn't known here, and isn't lost by changing something else.
        let hadPicture = recipe.picture.flatMap(FoodPicture.init(rawValue:))
        return RecipeTemplateModel(
            id: recipe.recipeId,
            authorId: recipe.authorId,
            name: trimmedName,
            description: recipe.description,
            imageURL: recipe.imageURL,
            picture: picture == hadPicture ? recipe.picture : picture?.rawValue,
            dateCreated: recipe.dateCreated,
            dateModified: .now,
            ingredients: ingredients,
            clickCount: recipe.clickCount,
            bookmarkCount: recipe.bookmarkCount,
            favouriteCount: recipe.favouriteCount,
            servingQuantity: servings,
            totalWeight: cookedWeight.flatMap { $0 > 0 ? $0 : nil },
            preparationSteps: writtenSteps,
            prepTimeMins: prepMinutes.flatMap { $0 > 0 ? $0 : nil },
            cookTimeMins: cookMinutes.flatMap { $0 > 0 ? $0 : nil },
            sourceURL: trimmedLink.isEmpty ? nil : trimmedLink
        )
    }
}

extension RecipeTemplateModel {
    /// The same recipe with a food in it changed, at the amount it had.
    func with(_ food: FoodModel) -> RecipeTemplateModel {
        var draft = CreateRecipeDraft(editing: self)
        draft.ingredients = ingredients.map { ingredient in
            guard ingredient.id == food.id else { return ingredient }
            // A count stays one. Grams or milliliters follow how the food is measured now.
            return RecipeIngredientModel(ingredient: food, amount: ingredient.amount, unit: ingredient.unit == .units ? .units : nil)
        }
        return draft.changed(self)
    }
}
