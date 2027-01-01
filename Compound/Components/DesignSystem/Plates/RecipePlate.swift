//
//  RecipePlate.swift
//  Compound
//

import SwiftUI

/// What stands for a recipe. Worked out each time from its name and what goes in it, so it follows a change
/// and nothing more is saved.
enum RecipePicture: Equatable {
    /// The one picked for it, or the dish has a drawing of its own: pancakes are pancakes, not flour, milk and eggs.
    case dish(FoodPicture)
    /// A plate with the foods that weigh the most, the heaviest first. With none, it waits to be filled.
    case plate([FoodPicture])

    /// "Chicken and Rice" names foods, not a dish, so it gets the plate.
    init(name: String, ingredients: [RecipeIngredientModel], picked: FoodPicture? = nil) {
        if let picked {
            self = .dish(picked)
        } else if let dish = FoodPicture(named: name), dish.isDish {
            self = .dish(dish)
        } else {
            self = .plate(Self.heaviest(in: ingredients))
        }
    }

    /// The one drawing it is, if it is no plate.
    var drawing: FoodPicture? {
        guard case .dish(let drawing) = self else { return nil }
        return drawing
    }
}

// MARK: - The heaviest foods

extension RecipePicture {
    static let mostOnAPlate = 3

    /// The drawings of the heaviest foods. Water and stock stay off, or they would fill most plates. A food
    /// with no drawing, or with one that is there already, gives its place to the next. A milliliter counts as
    /// a gram.
    static func heaviest(in ingredients: [RecipeIngredientModel]) -> [FoodPicture] {
        var weights: [String: Double] = [:]
        var foods: [FoodModel] = []
        for ingredient in ingredients {
            if weights[ingredient.id] == nil { foods.append(ingredient.ingredient) }
            weights[ingredient.id, default: 0] += NutritionScaling.baseAmount(of: ingredient)
        }
        let heaviest = foods
            .filter { (weights[$0.ingredientId] ?? 0) > 0 && !isCookingLiquid($0.name) }
            .sorted { (weights[$0.ingredientId] ?? 0) > (weights[$1.ingredientId] ?? 0) }
        var pictures: [FoodPicture] = []
        for food in heaviest where pictures.count < mostOnAPlate {
            guard let picture = food.chosenPicture ?? FoodPicture(named: food.name) else { continue }
            // An empty plate can be picked for a food, and is nothing to put on one.
            if picture != .plate, !pictures.contains(picture) { pictures.append(picture) }
        }
        return pictures
    }

    /// "Chicken Stock, low salt" and "Caldo de pollo", but not "Tuna in Water" or "Water Chestnuts": English
    /// says what a thing is last, and Spanish first.
    static func isCookingLiquid(_ name: String) -> Bool {
        let title = name.split { ",(".contains($0) }.first.map(String.init) ?? name
        let words = title.lowercased().split { !$0.isLetter }.map(String.init)
        guard let first = words.first, let last = words.last else { return false }
        if ["agua", "caldo"].contains(first) { return true }
        return ["water", "stock", "broth", "bouillon"].contains(last) && Set(words).isDisjoint(with: ["in", "with"])
    }
}

// MARK: - A logged meal

extension RecipePicture {
    static let mostInAMeal = 5

    /// The meal's foods on a plate, the heaviest first, or its one dish. A food that fits no drawing is left out.
    init(meal: MealLogModel) {
        let foods = meal.items.enumerated().sorted { first, second in
            let weight = { (item: MealItemModel) in item.resolvedGrams ?? item.resolvedMilliliters ?? 0 }
            return (-weight(first.element), first.offset) < (-weight(second.element), second.offset)
        }
        var pictures: [FoodPicture] = []
        for food in foods where !Self.isCookingLiquid(food.element.displayName) {
            guard let picture = FoodPicture(named: food.element.displayName), picture != .plate else { continue }
            if !pictures.contains(picture) { pictures.append(picture) }
        }
        if pictures.count == 1, pictures[0].isDish {
            self = .dish(pictures[0])
        } else {
            self = .plate(Array(pictures.prefix(Self.mostInAMeal)))
        }
    }
}

extension RecipeTemplateModel {
    var shownPicture: RecipePicture {
        RecipePicture(name: name, ingredients: ingredients, picked: picture.flatMap(FoodPicture.init(rawValue:)))
    }
}

extension RecentPick {
    /// A recipe's picture, or `nil` for a food.
    var recipePicture: RecipePicture? {
        guard case .recipe(let recipe) = self else { return nil }
        return recipe.shownPicture
    }
}

// MARK: - Drawn

/// A recipe's picture: its dish, or its plate.
struct RecipeArt: View {
    static let listSize: CGFloat = 56
    static let pageSize: CGFloat = 96

    let picture: RecipePicture
    var size: CGFloat = listSize
    /// The foods drop onto their plate one after another when it is put up.
    var isServed = false

    var body: some View {
        Group {
            switch picture {
            case .dish(let dish): Image(dish.assetName).resizable().scaledToFit()
            case .plate(let foods): RecipePlate(foods: foods, size: size, isServed: isServed)
            }
        }
        .frame(width: size, height: size)
        .reducedMotionAnimation(.plate, value: picture)
        .accessibilityHidden(true)
    }
}

private struct RecipePlate: View {
    let foods: [FoodPicture]
    let size: CGFloat
    let isServed: Bool

    var body: some View {
        ZStack {
            Image("FoodArt/recipePlate").resizable().scaledToFit()
            ForEach(Array(zip(foods, places).enumerated()), id: \.element.0) { index, spot in
                let (food, place) = spot
                Image(food.assetName)
                    .resizable()
                    .scaledToFit()
                    .frame(width: size * place.size, height: size * place.size)
                    .drops(index, when: isServed)
                    .position(x: size * place.center.x, y: size * place.center.y)
                    .transition(.opacity)
            }
        }
    }

    /// Where a drawing sits and how big it is, as shares of the plate.
    private struct Place {
        let center: UnitPoint
        let size: CGFloat
    }

    private var places: [Place] {
        switch foods.count {
        case 0, 1: [Place(center: UnitPoint(x: 0.5, y: 0.49), size: 0.62)]
        case 2: [Place(center: UnitPoint(x: 0.35, y: 0.42), size: 0.47), Place(center: UnitPoint(x: 0.65, y: 0.57), size: 0.44)]
        case 3:
            [
                Place(center: UnitPoint(x: 0.5, y: 0.31), size: 0.44),
                Place(center: UnitPoint(x: 0.31, y: 0.62), size: 0.4),
                Place(center: UnitPoint(x: 0.68, y: 0.62), size: 0.4)
            ]
        case 4:
            [
                Place(center: UnitPoint(x: 0.35, y: 0.34), size: 0.39),
                Place(center: UnitPoint(x: 0.66, y: 0.34), size: 0.37),
                Place(center: UnitPoint(x: 0.33, y: 0.64), size: 0.36),
                Place(center: UnitPoint(x: 0.66, y: 0.65), size: 0.36)
            ]
        default:
            [
                Place(center: UnitPoint(x: 0.35, y: 0.28), size: 0.36),
                Place(center: UnitPoint(x: 0.66, y: 0.3), size: 0.33),
                Place(center: UnitPoint(x: 0.22, y: 0.56), size: 0.31),
                Place(center: UnitPoint(x: 0.47, y: 0.7), size: 0.35),
                Place(center: UnitPoint(x: 0.72, y: 0.59), size: 0.29)
            ]
        }
    }
}

#Preview {
    let pictures: [RecipePicture] = [
        .plate([.chicken, .rice, .broccoli]), .plate([.chicken, .rice, .broccoli, .carrot]), .plate([.steak, .bread, .lentils, .potato, .cheese]),
        .plate([.eggs, .cheese]), .plate([.potato]), .plate([]), .dish(.pancakes)
    ]
    VStack(spacing: Spacing.xl) {
        ForEach(Array(pictures.enumerated()), id: \.offset) { _, picture in
            HStack(spacing: Spacing.xl) {
                RecipeArt(picture: picture)
                RecipeArt(picture: picture, size: RecipeArt.pageSize)
            }
        }
    }
    .padding()
    .background(Color.surface)
}
