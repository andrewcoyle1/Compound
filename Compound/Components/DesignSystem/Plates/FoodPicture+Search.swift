//
//  FoodPicture+Search.swift
//  Compound
//

import Foundation

/// Finding a drawing in the picker, by what it's called or by another word for it, in English or Spanish.
extension FoodPicture {
    /// The drawings that fit what was typed, best first. Part of a word or a typo counts only when no word starts
    /// with it: "egg" is not every veggie, and "steak" is no shake.
    static func matching(_ text: String) -> [FoodPicture] {
        let said = FuzzySearch.normalized(text)
        guard !said.isEmpty else { return [] }
        let starting = inPickerOrder.filter { picture in
            texts(of: picture).joined().contains { $0.hasPrefix(said) || $0.contains(" " + said) }
        }
        let found = FuzzySearch.search(starting.isEmpty ? inPickerOrder : starting, for: said) { texts(of: $0) }
        if !found.isEmpty { return found }
        // "Chicken with rice" is no drawing's name, but a food called that is shown with the chicken.
        if let picture = FoodPicture(named: text) { return [picture] }
        // Typos count from the fifth letter, so "chik", on its way to "chiken", keeps what "chi" found.
        return said.count == 4 ? matching(String(said.dropLast())) : []
    }

    private static func texts(of picture: FoodPicture) -> [[String]] { searchTexts[picture] ?? [] }

    private static let inPickerOrder = FoodPictureGroup.allCases.flatMap(\.pictures)

    /// What each can be found by: its name and its words, then the kinds of food it is.
    private static let searchTexts: [FoodPicture: [[String]]] = {
        var kindsOf: [FoodPicture: [String]] = [:]
        for (said, pictures) in kinds {
            for picture in pictures { kindsOf[picture, default: []] += forms(of: said) }
        }
        return inPickerOrder.reduce(into: [:]) { all, picture in
            all[picture] = [[FuzzySearch.normalized(picture.title)] + forms(of: words[picture] ?? ""), kindsOf[picture] ?? []]
        }
    }()

    /// Each word as it is listed, and its plurals.
    private static func forms(of said: String) -> [String] {
        said.split(separator: ",")
            .map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }
            .flatMap { [$0, $0 + "s", $0 + "es"] }
    }

    /// Words for many drawings at once. They only find a drawing here: a food called "Fruit" doesn't get one by them.
    private static let kinds: [(said: String, pictures: [FoodPicture])] = [
        ("vegetable, veg, veggie, verdura, vegetal, hortaliza", FoodPictureGroup.vegetables.pictures),
        ("fruit, fruta", FoodPictureGroup.fruit.pictures),
        ("meat, carne", [
            .chicken, .chickenBreast, .turkey, .steak, .groundBeef, .porkChop, .ham, .bacon, .sausage, .meatballs, .nuggets, .jerky
        ]),
        ("seafood, marisco", [.fish, .salmon, .shrimp, .sushi]),
        ("dairy, lacteo", FoodPictureGroup.dairy.pictures),
        ("grain, carb, cereal, carbohidrato", FoodPictureGroup.grains.pictures),
        ("meal, dish, lunch, dinner, comida, plato, almuerzo, cena", FoodPictureGroup.meals.pictures),
        ("breakfast, desayuno", [
            .eggs, .boiledEgg, .yogurt, .bread, .bagel, .croissant, .oats, .cereal, .granola, .pancakes, .waffle, .omelet,
            .overnightOats, .breakfastPlate, .scrambledEggs, .avocadoToast, .smoothieBowl, .yogurtBowl, .frenchToast
        ]),
        ("fast food, takeout, takeaway, comida rapida", [.nuggets, .burger, .hotDog, .burrito, .taco, .pizza, .fries, .fishAndChips]),
        ("dessert, snack, treat, postre, dulce, merienda", FoodPictureGroup.sweets.pictures),
        ("drink, beverage, bebida", FoodPictureGroup.drinks.pictures),
        ("alcohol, alcoholic drink", [.beer, .wine, .cocktail]),
        ("sauce, condiment, salsa, condimento", [.ketchup, .mustard, .mayo, .soySauce, .pastaSauce, .vinegar]),
        ("container, packaging, envase, recipiente", [.tub, .can, .jar, .bottle, .box, .pouch]),
        ("tub, tarrina", [.tub]),
        ("empty plate, plato vacio", [.plate]),
        ("plate of food", [.mixedPlate]),
        ("salt and spices, sal y especias", [.spices]),
        ("tarta salada", [.pie]),
        ("empanadillas chinas", [.dumplings])
    ]
}
