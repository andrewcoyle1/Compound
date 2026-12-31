//
//  FoodPicture.swift
//  Compound
//

import SwiftUI

/// The food drawings the app comes with: Claude's own, in `Assets.xcassets/FoodArt`. A food gets one by the
/// words in its name, in English or Spanish, and an empty plate when no drawing fits. The names are
/// stored on foods: never rename or remove one.
enum FoodPicture: String, CaseIterable {
    case garlic, onion, tomato, cherryTomatoes, carrot, broccoli, cauliflower, spinach, lettuce, cabbage, brusselsSprouts, bellPepper
    case chili, cucumber, zucchini, eggplant, mushroom, corn, peas, greenBeans, asparagus, celery, leek, potato, sweetPotato, beetroot
    case radish, pumpkin, ginger, olives, herbs
    case apple, banana, orange, lemon, lime, grapefruit, berries, strawberry, raspberry, cherries, grapes, pear, peach, plum, mango
    case pineapple, kiwi, watermelon, melon, coconut, pomegranate, fig, dates, raisins, avocado
    case chicken, chickenBreast, turkey, steak, groundBeef, porkChop, ham, bacon, sausage, meatballs, nuggets, jerky, salmon, fish, shrimp
    case sushi, eggs, boiledEgg, tofu, beans, chickpeas, lentils
    case milk, plantMilk, yogurt, cheese, mozzarella, butter, cream
    case bread, breadRoll, baguette, bagel, croissant, tortilla, crackers, riceCakes, rice, couscous, pasta, noodles, oats, cereal, granola
    case pancakes, waffle, flour
    case mixedPlate, salad, soup, stew, curry, stirFry, sandwich, burger, hotDog, burrito, taco, pizza, lasagna, fries, skewers, dumplings
    case falafel, hummus, pie, readyMeal, bolognese, omelet, roastPotatoes, overnightOats, riceBowl, chiliBowl, risotto, friedRice
    case macAndCheese, roastDinner, fishAndChips, breakfastPlate, mashedPotatoes, casserole, wrap, scrambledEggs, avocadoToast, enchiladas
    case quesadilla, roastVegetables, smoothieBowl, yogurtBowl, frenchToast, cottagePie, stuffedPeppers, pokeBowl, plate
    case chocolate, proteinBar, cookie, brownie, cake, bananaBread, energyBalls, muffin, donut, iceCream, pudding, candy, packet, popcorn
    case pretzel, nuts, seeds, honey, jam, syrup, sugar
    case water, coffee, tea, hotChocolate, juice, smoothie, shake, sportsDrink, soda, beer, wine, cocktail
    case proteinPowder, pills, peanutButter, oil, vinegar, ketchup, mustard, mayo, soySauce, pastaSauce, spices, tub, can, jar, bottle, box
    case pouch

    var assetName: String { "FoodArt/\(rawValue)" }

    /// What VoiceOver calls it, and what the picker says is chosen. One string each in `Localizable.xcstrings`,
    /// kept by hand because Xcode can't see the key here.
    var title: String { Bundle.main.localizedString(forKey: "foodPicture.\(rawValue)", value: nil, table: nil) }
}

/// How the picker sorts the drawings.
enum FoodPictureGroup: CaseIterable {
    case vegetables, fruit, protein, dairy, grains, meals, sweets, drinks, pantry

    var title: String {
        switch self {
        case .vegetables: String(localized: "foodPictureGroup.vegetables", defaultValue: "Vegetables")
        case .fruit: String(localized: "foodPictureGroup.fruit", defaultValue: "Fruit")
        case .protein: String(localized: "foodPictureGroup.protein", defaultValue: "Meat, Fish and Beans")
        case .dairy: String(localized: "foodPictureGroup.dairy", defaultValue: "Dairy")
        case .grains: String(localized: "foodPictureGroup.grains", defaultValue: "Bread and Grains")
        case .meals: String(localized: "foodPictureGroup.meals", defaultValue: "Meals")
        case .sweets: String(localized: "foodPictureGroup.sweets", defaultValue: "Sweets and Snacks")
        case .drinks: String(localized: "foodPictureGroup.drinks", defaultValue: "Drinks")
        case .pantry: String(localized: "foodPictureGroup.pantry", defaultValue: "Jars and Packets")
        }
    }

    var pictures: [FoodPicture] {
        switch self {
        case .vegetables:
            [
                .garlic, .onion, .tomato, .cherryTomatoes, .carrot, .broccoli, .cauliflower, .spinach, .lettuce, .cabbage,
                .brusselsSprouts, .bellPepper, .chili, .cucumber, .zucchini, .eggplant, .mushroom, .corn, .peas, .greenBeans,
                .asparagus, .celery, .leek, .potato, .sweetPotato, .beetroot, .radish, .pumpkin, .ginger, .olives, .herbs
            ]
        case .fruit:
            [
                .apple, .banana, .orange, .lemon, .lime, .grapefruit, .berries, .strawberry, .raspberry, .cherries, .grapes,
                .pear, .peach, .plum, .mango, .pineapple, .kiwi, .watermelon, .melon, .coconut, .pomegranate, .fig, .dates,
                .raisins, .avocado
            ]
        case .protein:
            [
                .chicken, .chickenBreast, .turkey, .steak, .groundBeef, .porkChop, .ham, .bacon, .sausage, .meatballs, .nuggets,
                .jerky, .salmon, .fish, .shrimp, .sushi, .eggs, .boiledEgg, .tofu, .beans, .chickpeas, .lentils
            ]
        case .dairy:
            [
                .milk, .plantMilk, .yogurt, .cheese, .mozzarella, .butter, .cream
            ]
        case .grains:
            [
                .bread, .breadRoll, .baguette, .bagel, .croissant, .tortilla, .crackers, .riceCakes, .rice, .couscous, .pasta,
                .noodles, .oats, .cereal, .granola, .pancakes, .waffle, .flour
            ]
        case .meals:
            [
                .mixedPlate, .salad, .soup, .stew, .curry, .stirFry, .sandwich, .burger, .hotDog, .burrito, .taco, .pizza,
                .lasagna, .fries, .skewers, .dumplings, .falafel, .hummus, .pie, .readyMeal, .bolognese, .omelet, .roastPotatoes,
                .overnightOats, .riceBowl, .chiliBowl, .risotto, .friedRice, .macAndCheese, .roastDinner, .fishAndChips,
                .breakfastPlate, .mashedPotatoes, .casserole, .wrap, .scrambledEggs, .avocadoToast, .enchiladas, .quesadilla,
                .roastVegetables, .smoothieBowl, .yogurtBowl, .frenchToast, .cottagePie, .stuffedPeppers, .pokeBowl, .plate
            ]
        case .sweets:
            [
                .chocolate, .proteinBar, .cookie, .brownie, .cake, .bananaBread, .energyBalls, .muffin, .donut, .iceCream,
                .pudding, .candy, .packet, .popcorn, .pretzel, .nuts, .seeds, .honey, .jam, .syrup, .sugar
            ]
        case .drinks:
            [
                .water, .coffee, .tea, .hotChocolate, .juice, .smoothie, .shake, .sportsDrink, .soda, .beer, .wine, .cocktail
            ]
        case .pantry:
            [
                .proteinPowder, .pills, .peanutButter, .oil, .vinegar, .ketchup, .mustard, .mayo, .soySauce, .pastaSauce, .spices,
                .tub, .can, .jar, .bottle, .box, .pouch
            ]
        }
    }
}

extension FoodModel {
    /// The drawing its owner picked for it.
    var chosenPicture: FoodPicture? { picture.flatMap(FoodPicture.init(rawValue:)) }
}

extension RecentPick {
    /// The drawing picked for it. A recipe has none to pick (`RecipePicture`).
    var picture: FoodPicture? {
        guard case .food(let food) = self else { return nil }
        return food.chosenPicture
    }
}

extension FoodPicture {
    /// Whether it is something made, which says more about a recipe than its foods do. A plate of separate foods is not.
    var isDish: Bool { Self.dishes.contains(self) }

    private static let dishes: Set<FoodPicture> = Set(FoodPictureGroup.meals.pictures)
        .subtracting([.plate, .mixedPlate])
        .union([
            .sushi, .meatballs, .nuggets, .bread, .breadRoll, .baguette, .bagel, .croissant, .crackers, .granola, .pancakes, .waffle,
            .proteinBar, .energyBalls, .bananaBread, .cookie, .brownie, .cake, .muffin, .donut, .iceCream, .pudding, .candy, .popcorn, .pretzel,
            .jam, .pastaSauce, .ketchup, .mayo, .vinegar, .tub, .coffee, .tea, .hotChocolate, .juice, .smoothie, .shake, .cocktail
        ])
}

/// The drawing picked for a food, else the one that fits its name, else an empty plate. Never a photo: `image_url` is
/// kept as stored, for the other apps, and not shown here. A recipe is shown as its own picture instead.
struct FoodArt: View {
    let name: String
    var picked: FoodPicture?
    /// `nil` for a food.
    var recipe: RecipePicture?
    var size: CGFloat = ControlSize.thumbnail

    var body: some View {
        if let recipe {
            RecipeArt(picture: recipe)
        } else if let picture = picked ?? FoodPicture.shown(for: name) {
            Image(picture.assetName)
                .resizable()
                .scaledToFit()
                .frame(width: size, height: size)
                .accessibilityHidden(true)
        }
    }
}

#Preview {
    ScrollView {
        PlateGrid(columns: 6) {
            ForEach(FoodPicture.allCases, id: \.self) { picture in
                Image(picture.assetName).resizable().scaledToFit().frame(width: 48, height: 48)
            }
        }
        .padding()
    }
    .background(Color.canvas)
}
