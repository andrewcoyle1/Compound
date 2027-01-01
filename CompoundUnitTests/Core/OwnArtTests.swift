//
//  OwnArtTests.swift
//  CompoundUnitTests
//

import Foundation
import SwiftUI
import Testing
import UIKit
@testable import Compound

/// The app's own drawings: the muscle map, the food pictures and the weight plates.
@MainActor
struct OwnArtTests {

    // MARK: - The muscle map

    /// Serratus is the one muscle with no shape of its own.
    @Test("Test Every Muscle But One Is Drawn", arguments: BodyFigure.allCases)
    func testMusclesDrawn(figure: BodyFigure) {
        let drawn = Set(BodySide.allCases.flatMap { $0.muscles(of: figure).keys })
        #expect(Set(Muscles.allCases).subtracting(drawn) == [.serratus])
    }

    @Test("Test Every Shape Is Inside Its Side", arguments: BodyFigure.allCases)
    func testInside(figure: BodyFigure) {
        let box = CGRect(origin: .zero, size: BodySide.size)
        for side in BodySide.allCases {
            #expect(box.contains(side.silhouette(of: figure).boundingRect))
            #expect(box.contains(side.hair(of: figure).boundingRect))
        }
    }

    @Test("Test A Tap Finds The Muscle Under It", arguments: BodyFigure.allCases)
    func testTap(figure: BodyFigure) {
        let sides = BodySide.allCases
        #expect(MuscleMap.muscle(at: CGPoint(x: 97, y: 108), sides: sides, of: figure) == .chest)
        #expect(MuscleMap.muscle(at: CGPoint(x: 63, y: 108), sides: sides, of: figure) == .chest)
        #expect(MuscleMap.muscle(at: CGPoint(x: 160 + 100, y: 230), sides: sides, of: figure) == .glutes)
        #expect(MuscleMap.muscle(at: CGPoint(x: 5, y: 5), sides: sides, of: figure) == nil)
        #expect(MuscleMap.muscle(at: CGPoint(x: -1, y: 108), sides: sides, of: figure) == nil)
        #expect(MuscleMap.muscle(at: CGPoint(x: 400, y: 108), sides: sides, of: figure) == nil)
    }

    @Test("Test A Close-Up Shows The Side With The Main Muscles")
    func testFocus() throws {
        let row = try #require(MuscleFocus([.lats: .primary, .biceps: .secondary]).frame())
        #expect(row.side == .back)
        let press = try #require(MuscleFocus([.chest: .primary, .triceps: .secondary]).frame())
        #expect(press.side == .front)
        #expect(press.square.minY >= 4 && press.square.maxY <= BodySide.size.height)
        #expect(MuscleFocus([:]).frame() == nil)
        #expect(MuscleFocus([.serratus: .primary]).frame() == nil)
        // The drawing has no serratus, so what helps it is shown.
        #expect(MuscleFocus([.serratus: .primary, .chest: .secondary]).frame()?.side == .front)
    }

    private func exercise(_ id: String, name: String = "My Own", muscles: [Muscles: MuscleTargetType]) -> ExerciseModel {
        ExerciseModel(
            id: id, authorId: "me", name: name, trackableMetrics: [.weight, .reps], type: nil, laterality: nil,
            muscleGroups: muscles, isBodyweight: false, rangeOfMotion: 0, stability: 0, bodyWeightContribution: 0, alternateNames: []
        )
    }

    @Test("Test An Exercise With No Picture Is Drawn By Its Muscles")
    func testPicture() {
        let row = exercise("row", muscles: [.lats: .primary])
        let curl = exercise("curl", muscles: [.biceps: .primary])
        let blank = exercise("blank", muscles: [:])
        let squat = exercise("squat", name: "Barbell Squat", muscles: [.quads: .primary])

        #expect(ExercisePicture(row).focus == MuscleFocus(row))
        #expect(ExercisePicture(squat).imageName == "BarbellSquat")
        #expect(ExercisePicture(squat).focus == nil)
        #expect(ExercisePicture(blank).isEmpty)

        // A picture stands for a workout before muscles do.
        #expect(ExercisePicture.first(of: [blank, row, squat]).imageName == "BarbellSquat")
        #expect(ExercisePicture.first(of: [blank, row]).focus == MuscleFocus(row))
        #expect(ExercisePicture.first(of: [blank]).isEmpty)

        #expect(ExercisePicture.few(of: [blank, row, row, squat, curl, exercise("press", muscles: [.chest: .primary])])
            == [row, squat, curl].map { ExercisePicture($0) })
    }

    @Test("Test A Logged Exercise Finds Its Muscles By Id")
    func testOwnMuscles() {
        let row = exercise("row", muscles: [.lats: .primary])
        let own = OwnExerciseMuscles([row, exercise("blank", muscles: [:])])
        #expect(own["row"] == MuscleFocus(row))
        #expect(own["blank"] == nil)
        #expect(own["other"] == nil)
        #expect(own[nil] == nil)
    }

    @Test("Test The Figure Is The Man Unless They Said Female")
    func testFigure() {
        #expect(BodyFigure(.female) == .woman)
        #expect(BodyFigure(.male) == .man)
        #expect(BodyFigure(.preferNotToSay) == .man)
        #expect(BodyFigure(nil) == .man)
    }

    @Test("Test A Picture With No Woman In It Keeps Its Name")
    func testPictureNames() {
        for name in ["https://example.com/mine.jpg", "NoSuchPicture", ""] {
            #expect(BodyFigure.woman.picture(name) == name)
        }
        #expect(BodyFigure.man.picture("BarbellSquat") == "BarbellSquat")
    }

    // MARK: - Food

    @Test("Test Every Food Picture Is In The App")
    func testAssets() {
        for picture in FoodPicture.allCases {
            #expect(UIImage(named: picture.assetName) != nil, "\(picture.rawValue)")
        }
    }

    @Test("Test Every Food Picture Has A Name In Both Languages")
    func testTitles() throws {
        for language in ["en", "es"] {
            let path = try #require(Bundle.main.path(forResource: language, ofType: "lproj"))
            let bundle = try #require(Bundle(path: path))
            for picture in FoodPicture.allCases {
                let key = "foodPicture.\(picture.rawValue)"
                #expect(bundle.localizedString(forKey: key, value: nil, table: nil) != key, "\(language) \(key)")
            }
        }
    }

    @Test("Test Every Food Picture Is In One Group Of The Picker")
    func testGroups() {
        let grouped = FoodPictureGroup.allCases.flatMap(\.pictures)
        #expect(grouped.count == FoodPicture.allCases.count)
        #expect(Set(grouped) == Set(FoodPicture.allCases))
    }

    @Test("Test A Food Gets Its Picture By Its Name", arguments: [
        ("Chicken Breast, grilled", FoodPicture.chickenBreast),
        ("Peanut Butter", .peanutButter),
        ("Almond Milk", .plantMilk),
        ("Whey Protein", .proteinPowder),
        ("Plátano", .banana),
        ("Huevos revueltos", .scrambledEggs),
        ("Sweet Potato", .sweetPotato),
        ("Garlic", .garlic),
        ("Cherry Tomatoes", .cherryTomatoes),
        ("Tomates cherry", .cherryTomatoes),
        ("Apple Juice", .juice),
        ("Chocolate Milk", .milk),
        ("Eggplant", .eggplant),
        ("Tomato", .tomato),
        ("Rice Pudding Ice Cream", .iceCream),
        ("Banana Bread", .bananaBread),
        ("Strawberry yogurt", .yogurt),
        ("Greek Yogurt Strawberry", .yogurt),
        ("Yogur de fresa", .yogurt),
        ("Whey Protein Chocolate", .proteinPowder),
        ("Chicken and rice", .chicken),
        ("Arroz con pollo", .rice),
        ("Tomato Soup", .soup),
        ("Sopa de tomate", .soup),
        ("Chicken Caesar Salad", .salad),
        ("Peanut butter cookies", .cookie),
        ("Peanut Butter Protein Bar", .proteinBar),
        ("Garlic bread", .bread),
        ("Garlic chicken thighs", .chicken),
        ("Lemon chicken", .chicken),
        ("Milk chocolate", .chocolate),
        ("Canned tuna", .fish),
        ("Tinned tomatoes", .tomato),
        ("Baked beans in tomato sauce", .beans),
        ("Butter chicken", .curry),
        ("Olive oil", .oil),
        ("Potato salad", .salad),
        ("Pechuga de pollo", .chickenBreast),
        ("Tortilla de patatas", .omelet),
        ("Tortilla wrap", .wrap),
        ("Tortilla chips", .packet),
        ("Salted crisps", .packet),
        ("Coca-Cola Zero", .soda),
        ("Cheese burger", .burger),
        ("Classic Margherita Pizza", .pizza),
        ("Oat Flour", .flour),
        ("Oat and Raisin Cookies", .cookie),
        ("Protein Pancakes", .pancakes),
        ("Protein Smoothie", .smoothie),
        ("Sourdough Toast", .bread),
        ("Vegan Buddha Bowl", .salad),
        ("Whole Milk", .milk),
        ("Tomato Sauce", .pastaSauce),
        ("Chickpeas", .chickpeas),
        ("Spinach", .spinach),
        ("Rolled Oats", .oats),
        ("Quinoa", .couscous),
        ("Broth", .soup),
        ("Fresh Mozzarella", .mozzarella),
        ("Almond Butter", .peanutButter),
        ("Black pepper", .spices),
        ("Pizza Dough", .pizza),
        ("Zumo de naranja", .juice),
        ("Café con leche", .coffee),
        ("Pan de ajo", .bread),
        ("Beef mince 5% fat", .groundBeef),
        ("Lean ground beef", .groundBeef),
        ("Steak pie", .pie),
        ("Beef stew", .stew),
        ("Filete de salmón", .salmon),
        ("Pimientos rojos", .bellPepper),
        ("Strawberries", .strawberry),
        ("Leche de almendras", .plantMilk),
        ("Mantequilla de cacahuete", .peanutButter),
        ("Coconut water", .water),
        ("Beef burger", .burger),
        ("Pork sausages", .sausage),
        ("Bistec de res", .steak),
        ("Carne picada de ternera", .groundBeef),
        ("Tesco, chicken breast", .chickenBreast),
        ("Mixed berries", .berries),
        ("Nuez", .nuts),
        ("Peas", .peas),
        ("Rice cakes", .riceCakes),
        ("Prawn curry", .curry),
        ("Cream cheese", .tub),
        ("Honey nut cereal", .cereal),
        ("Fish and chips", .fishAndChips),
        ("Steak and eggs", .steak),
        ("Mac & cheese", .macAndCheese),
        ("Garlic mushrooms", .mushroom),
        ("Tuna sandwich", .sandwich),
        ("Egg fried rice", .friedRice),
        ("Chocolate chip cookie", .cookie),
        ("Beef", .steak),
        ("2% milk", .milk),
        ("Té verde", .tea),
        ("Green beans", .greenBeans),
        ("Hard-boiled eggs", .boiledEgg),
        ("Semi-skimmed milk", .milk),
        ("Oat milk barista", .plantMilk),
        ("Red bell pepper", .bellPepper),
        ("Turkey breast", .chickenBreast),
        ("Turkey bacon", .bacon),
        ("Ham and cheese sandwich", .sandwich),
        ("Ice cream sandwich", .sandwich),
        ("Chilli con carne", .chiliBowl),
        ("Chicken noodle soup", .soup),
        ("Pain au chocolat", .croissant),
        ("Judías verdes", .greenBeans),
        ("Patatas fritas", .fries),
        ("Medjool dates", .dates),
        ("Mashed potatoes", .mashedPotatoes),
        ("Watermelon", .watermelon),
        ("Tinned peaches", .peach),
        ("Tomato ketchup", .ketchup),
        ("Cottage cheese", .tub),
        ("Vitamin D", .pills),
        ("Energy gel", .pouch),
        ("Glass of red wine", .wine),
        ("Hot chocolate", .hotChocolate),
        ("Cinnamon roll", .breadRoll),
        ("Caramel latte", .coffee),
        ("Vanilla protein powder", .proteinPowder),
        ("Scrambled eggs on toast", .scrambledEggs),
        ("Salmón ahumado", .salmon),
        ("Gambas al ajillo", .shrimp),
        ("Cherry tomatoes, vine", .cherryTomatoes),
        ("Apple pie", .pie),
        ("Brown rice", .rice),
        ("Peanut butter and jam", .peanutButter),
        ("Pepperoni pizza", .pizza),
        ("Beef lasagne", .lasagna),
        ("Cherries", .cherries),
        ("Chips", .packet),
        ("Cashew nuts", .nuts),
        ("Coconut oil", .oil),
        ("Lemon cheesecake", .cake),
        ("Nachos", .packet),
        ("Lentil curry", .curry),
        ("Protein shake", .shake),
        ("Cheese & onion crisps", .packet),
        ("Salt & vinegar crisps", .packet),
        ("Mac n cheese", .macAndCheese),
        ("Ham and cheese", .ham),
        ("Chicken and salad", .chicken),
        ("Chicken & mushroom pie", .pie),
        ("Arroz con leche", .rice),
        ("Atún en lata", .fish),
        ("Galletas de avena y pasas", .cookie),
        ("Black beans", .beans),
        ("Eggs and bacon", .eggs),
        ("Rice and beans", .rice),
        ("Spaghetti Bolognese", .bolognese),
        ("Espaguetis a la boloñesa", .bolognese),
        ("Cheese omelette", .omelet),
        ("Roast potatoes", .roastPotatoes),
        ("Overnight oats with berries", .overnightOats),
        ("Rice bowl", .riceBowl),
        ("Chicken Rice Bowl", .chicken),
        ("Salmon rice bowl", .salmon),
        ("Turkey chili", .chiliBowl),
        ("Beef and bean chili", .chiliBowl),
        ("Sweet chilli chicken", .chicken),
        ("Red chili", .chili),
        ("Chilli flakes", .spices),
        ("Mushroom risotto", .risotto),
        ("Sunday roast", .roastDinner),
        ("Full English breakfast", .breakfastPlate),
        ("Tuna pasta bake", .casserole),
        ("Chicken wrap", .wrap),
        ("Avocado toast", .avocadoToast),
        ("Avocado on toast with egg", .avocadoToast),
        ("Chicken enchiladas", .enchiladas),
        ("Roasted vegetables", .roastVegetables),
        ("Vegetable soup", .soup),
        ("Greek yogurt with granola", .yogurtBowl),
        ("Shepherd's pie", .cottagePie),
        ("Stuffed peppers", .stuffedPeppers),
        ("Salmon poke bowl", .pokeBowl),
        ("Peanut butter energy balls", .energyBalls),
        ("Chicken pasta", .pasta),
        ("Banana shake", .shake),
        ("Tarta de manzana", .cake)
    ])
    func testNames(name: String, picture: FoodPicture) {
        #expect(FoodPicture(named: name) == picture)
    }

    @Test("Test A Dish Is Something Made, And A Plate Of Foods Is Not")
    func testDishes() {
        #expect(FoodPicture(named: "Bolognese")?.isDish == true)
        #expect(FoodPicture(named: "Banana Shake")?.isDish == true)
        #expect(FoodPicture(named: "Rice Bowl")?.isDish == true)
        for name in ["Chicken Rice Bowl", "Chicken Pasta", "Meal Prep", "Salmon & Avocado"] {
            #expect(FoodPicture(named: name)?.isDish == false, "\(name)")
        }
        #expect(!FoodPicture.plate.isDish)
    }

    @Test("Test A Name Nothing Fits Is Shown With An Empty Plate")
    func testNoFit() {
        #expect(FoodPicture(named: "Xyzzy") == nil)
        #expect(FoodPicture.shown(for: "Xyzzy") == .plate)
        #expect(FoodPicture.shown(for: "Garlic") == .garlic)
    }

    @Test("Test A Food With No Name Gets None", arguments: ["", "  ", "100 %"])
    func testNoName(name: String) {
        #expect(FoodPicture.shown(for: name) == nil)
    }

    // MARK: - Finding a picture

    @Test("Test Every Food Picture Is Found First By Its Name In Both Languages")
    func testFoundByTitle() throws {
        for language in ["en", "es"] {
            let path = try #require(Bundle.main.path(forResource: language, ofType: "lproj"))
            let bundle = try #require(Bundle(path: path))
            for picture in FoodPicture.allCases {
                let title = bundle.localizedString(forKey: "foodPicture.\(picture.rawValue)", value: nil, table: nil)
                #expect(FoodPicture.matching(title).first == picture, "\(title)")
            }
        }
    }

    @Test("Test A Picture Is Found By Another Word For It", arguments: [
        ("prawns", FoodPicture.shrimp), ("aubergine", .eggplant), ("crisps", .packet), ("porridge", .oats), ("choc", .chocolate),
        ("mac & cheese", .macAndCheese), ("PIÑA", .pineapple), ("zumo", .juice), ("patatas fritas", .fries), ("brocolli", .broccoli),
        ("grilled chicken with rice", .chicken)
    ])
    func testFoundByWord(search: String, picture: FoodPicture) {
        #expect(FoodPicture.matching(search).first == picture)
    }

    @Test("Test A Kind Of Food Finds All Of It", arguments: [
        ("fruit", FoodPictureGroup.fruit), ("verduras", .vegetables), ("bebidas", .drinks), ("dessert", .sweets)
    ])
    func testFoundByKind(search: String, group: FoodPictureGroup) {
        #expect(Set(FoodPicture.matching(search)).isSuperset(of: group.pictures))
    }

    @Test("Test Part Of A Word Or A Typo Counts Only When Nothing Starts With It")
    func testFoundOnlyBest() {
        #expect(FoodPicture.matching("steak") == [.steak])
        #expect(FoodPicture.matching("tea") == [.tea])
        #expect(!FoodPicture.matching("egg").contains(.carrot))
    }

    @Test("Test A Typo In The Fourth Letter Doesn't Empty The List")
    func testFoundOnTheWay() {
        #expect(FoodPicture.matching("chik") == FoodPicture.matching("chi"))
        #expect(FoodPicture.matching("chik").contains(.chicken))
        #expect(FoodPicture.matching("zzzz") == [])
    }

    @Test("Test Nothing Is Found For Nothing", arguments: ["", "  ", "&", "xyzzy"])
    func testFoundNothing(search: String) {
        #expect(FoodPicture.matching(search) == [])
    }

    // MARK: - A recipe's plate

    private func ingredient(_ name: String, _ amount: Double, unit: IngredientAmountUnit = .grams, picked: FoodPicture? = nil) -> RecipeIngredientModel {
        let food = FoodModel(ingredientId: name, authorId: "me", name: name, measurementMethod: .weight, nutrients: [:], picture: picked?.rawValue)
        return RecipeIngredientModel(ingredient: food, amount: amount, unit: unit)
    }

    @Test("Test A Recipe's Plate Has Its Three Heaviest Foods")
    func testHeaviest() {
        let pictures = RecipePicture.heaviest(in: [
            ingredient("Olive Oil", 20), ingredient("Broccoli", 300), ingredient("Chicken Breast", 600), ingredient("Rice", 450)
        ])
        #expect(pictures == [.chickenBreast, .rice, .broccoli])
        #expect(RecipePicture.heaviest(in: []) == [])
        #expect(UIImage(named: "FoodArt/recipePlate") != nil)
    }

    /// A unit is 100 g, as it is for the recipe's nutrients.
    @Test("Test Each Way Of Measuring Is Weighed Alike")
    func testUnits() {
        let pictures = RecipePicture.heaviest(in: [
            ingredient("Rice", 150), ingredient("Eggs", 3, unit: .units), ingredient("Milk", 200, unit: .milliliters)
        ])
        #expect(pictures == [.eggs, .milk, .rice])
    }

    @Test("Test A Food Added Twice Weighs Both")
    func testTwice() {
        let pictures = RecipePicture.heaviest(in: [ingredient("Rice", 100), ingredient("Eggs", 150), ingredient("Rice", 100)])
        #expect(pictures == [.rice, .eggs])
    }

    @Test("Test The Next Food Takes The Place Of One With Nothing New To Show")
    func testNextInLine() {
        let pictures = RecipePicture.heaviest(in: [
            ingredient("Chicken Stock", 1_000), ingredient("Chicken Thighs", 500), ingredient("Chicken Wings", 400),
            ingredient("Xyzzy", 300), ingredient("Salt", 0), ingredient("Potatoes", 200), ingredient("Cheddar", 50)
        ])
        #expect(pictures == [.chicken, .potato, .cheese])
    }

    @Test("Test A Picked Drawing Goes On The Plate")
    func testPickedOnPlate() {
        #expect(RecipePicture.heaviest(in: [ingredient("Mystery", 100, picked: .avocado)]) == [.avocado])
        #expect(RecipePicture.heaviest(in: [ingredient("Mystery", 100, picked: .plate)]) == [])
    }

    @Test("Test A Dish With A Drawing Of Its Own Gets It", arguments: [
        ("Protein Pancakes", FoodPicture.pancakes), ("Banana Smoothie", .smoothie), ("Thai Green Curry", .curry),
        ("Tomato Soup", .soup), ("Banana Bread", .bananaBread), ("Tortitas de avena", .pancakes)
    ])
    func testDish(name: String, dish: FoodPicture) {
        #expect(RecipePicture(name: name, ingredients: [ingredient("Milk", 300)]) == .dish(dish))
    }

    @Test("Test Any Other Name Gets The Plate", arguments: ["Chicken and Rice", "Steak and Fries", "Salmon Bowl", "Tuesday's Dinner", ""])
    func testPlate(name: String) {
        #expect(RecipePicture(name: name, ingredients: [ingredient("Milk", 300)]) == .plate([.milk]))
        #expect(RecipePicture(name: name, ingredients: []) == .plate([]))
    }

    /// A drawing from a newer version is not known here, so the recipe goes by its name again.
    @Test("Test A Picked Drawing Comes Before The Dish And The Plate")
    func testPickedForRecipe() {
        func recipe(_ picture: String?) -> RecipeTemplateModel {
            RecipeTemplateModel.newRecipeTemplate(name: "Protein Pancakes", authorId: "me", picture: picture, ingredients: [ingredient("Milk", 300)])
        }
        #expect(recipe("waffle").shownPicture == .dish(.waffle))
        #expect(recipe("notDrawnYet").shownPicture == .dish(.pancakes))
        #expect(recipe(nil).shownPicture == .dish(.pancakes))
    }

    @Test("Test Water And Stock Stay Off", arguments: [
        ("Water", true), ("Boiling Water", true), ("Water (tap)", true), ("Vegetable Stock, low salt", true), ("Bone Broth", true),
        ("Agua", true), ("Caldo de pollo", true),
        ("Tuna in Water", false), ("Atún en agua", false), ("Water Chestnuts", false), ("Watermelon", false), ("", false)
    ])
    func testCookingLiquids(name: String, isLiquid: Bool) {
        #expect(RecipePicture.isCookingLiquid(name) == isLiquid)
    }

    // MARK: - Weight plates

    @Test("Test The Rack Holds What Is Earned And The Next One")
    func testRack() {
        let rack = Milestone.rack(.workouts, done: 27)
        #expect(rack.map(\.count) == [1, 10, 25, 50])
        #expect(rack.map(\.isEarned) == [true, true, true, false])
        #expect(Milestone.rack(.weeks, done: 0).map(\.count) == [4])
        #expect(Milestone.rack(.weeks, done: 500).allSatisfy { $0.isEarned })
    }

    @Test("Test Only A Round Number Earns A Plate")
    func testEarned() throws {
        let lifts = [ProgressLogs.Lift("bench", 80, 5)]
        let sessions = (0..<10).map { ProgressLogs.session($0, lifts) }
        let latest = try #require(sessions.first)
        #expect(Milestone.earned(by: latest, in: sessions)?.count == 10)
        #expect(Milestone.earned(by: latest, in: [])?.count == 1)
        #expect(Milestone.earned(by: latest, in: Array(sessions.prefix(3))) == nil)
        #expect(Milestone.earned(by: ProgressLogs.session(0, lifts, isFinished: false), in: []) == nil)
        // A deleted workout doesn't count.
        #expect(Milestone.earned(by: latest, in: [ProgressLogs.session(3, lifts, isDeleted: true)])?.count == 1)
    }
}
