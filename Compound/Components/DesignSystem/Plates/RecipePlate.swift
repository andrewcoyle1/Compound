//
//  RecipePlate.swift
//  Compound
//

import SwiftUI

/// What stands for a recipe. Worked out each time from its name and what goes in it, so it follows a change
/// and nothing more is saved.
enum RecipePicture: Equatable {
    /// The dish has a drawing of its own: pancakes are pancakes, not flour, milk and eggs.
    case dish(FoodPicture)
    /// A plate with the foods that weigh the most, the heaviest first. With none, it waits to be filled.
    case plate([FoodPicture])

    init(name: String, ingredients: [RecipeIngredientModel]) {
        if let dish = FoodPicture(named: name), Self.dishes.contains(dish) {
            self = .dish(dish)
        } else {
            self = .plate(Self.heaviest(in: ingredients))
        }
    }

    /// The drawings of something made, not of something that goes in it. "Chicken and Rice" names foods, so it
    /// gets the plate.
    static let dishes: Set<FoodPicture> = [
        .salad, .soup, .stew, .curry, .stirFry, .sandwich, .burger, .hotDog, .burrito, .taco, .pizza, .lasagna, .fries,
        .skewers, .dumplings, .falafel, .hummus, .pie, .sushi, .meatballs, .pancakes, .waffle, .granola, .bread, .breadRoll,
        .baguette, .bagel, .croissant, .crackers, .proteinBar, .cookie, .brownie, .cake, .muffin, .donut, .iceCream, .pudding,
        .popcorn, .pretzel, .candy, .jam, .tea, .coffee, .hotChocolate, .juice, .smoothie, .shake, .sportsDrink, .soda, .cocktail,
        .pastaSauce, .vinegar, .ketchup, .mayo, .tub
    ]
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

extension RecipeTemplateModel {
    var shownPicture: RecipePicture { RecipePicture(name: name, ingredients: ingredients) }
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

    var body: some View {
        Group {
            switch picture {
            case .dish(let dish): Image(dish.assetName).resizable().scaledToFit()
            case .plate(let foods): RecipePlate(foods: foods, size: size)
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

    var body: some View {
        ZStack {
            Image("FoodArt/recipePlate").resizable().scaledToFit()
            ForEach(Array(zip(foods, places)), id: \.0) { food, place in
                Image(food.assetName)
                    .resizable()
                    .scaledToFit()
                    .frame(width: size * place.size, height: size * place.size)
                    .position(x: size * place.x, y: size * place.y)
                    .transition(.opacity)
            }
        }
    }

    /// Where a drawing sits and how big it is, as shares of the plate.
    private struct Place {
        let x, y, size: CGFloat
    }

    private var places: [Place] {
        switch foods.count {
        case 0, 1: [Place(x: 0.5, y: 0.49, size: 0.62)]
        case 2: [Place(x: 0.35, y: 0.42, size: 0.47), Place(x: 0.65, y: 0.57, size: 0.44)]
        default: [Place(x: 0.5, y: 0.31, size: 0.44), Place(x: 0.31, y: 0.62, size: 0.4), Place(x: 0.68, y: 0.62, size: 0.4)]
        }
    }
}

#Preview {
    let pictures: [RecipePicture] = [.plate([.chicken, .rice, .broccoli]), .plate([.eggs, .cheese]), .plate([.potato]), .plate([]), .dish(.pancakes)]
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
