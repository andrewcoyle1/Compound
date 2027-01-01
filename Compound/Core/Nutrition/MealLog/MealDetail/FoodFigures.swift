//
//  FoodFigures.swift
//  Compound
//
//  A food's own figures put right, from a meal it is in or from Your Foods. Pure functions.
//

import Foundation

struct FoodFigures {
    enum Reach: Hashable, CaseIterable {
        /// The food from now on, and the meal it was found in.
        case mealToo
        case fromNowOn
    }

    static let keys: [NutrientKey] = [.calories, .protein, .carbs, .fatTotal]

    let item: MealItemModel
    /// The library's food, when it is the user's own to change. Without one only the meal changes.
    let food: FoodModel?
    /// Grams or milliliters of it in the meal, or how many.
    let base: Double
    let isLiquid: Bool
    /// The unit it is counted in when it has no weight, "serving": its figures are then of one.
    let countedIn: String?
    /// In 100 g, 100 ml, or one of what it is counted in.
    let original: NutrientMap
    private(set) var changed: [NutrientKey: Double] = [:]
    var reach: Reach = .mealToo
    private(set) var open: NutrientKey?
    private(set) var entry: KeypadEntry?
    /// How many figures the label changed.
    private(set) var fromLabel = 0

    /// `nil` for a count of a food with no size known.
    init?(item: MealItemModel, foods: [FoodModel], userId: String?) {
        guard item.sourceType == .ingredient else {
            self.init(counted: item)
            return
        }
        let library = foods.first { $0.ingredientId == item.sourceId }
        let weight = item.resolvedGrams ?? item.resolvedMilliliters ?? 0
        guard weight > 0 else { return nil }
        self.item = item
        base = weight
        isLiquid = item.resolvedGrams == nil
        countedIn = nil
        food = library.flatMap { userId != nil && $0.authorId == userId ? $0 : nil }
        original = food?.nutrients ?? item.nutrients.scaled(by: 100 / weight)
    }

    /// A quick add or a recipe, which has no food behind it to change: only the meal is put right.
    private init?(counted item: MealItemModel) {
        guard item.amount > 0, item.unit != "g", item.unit != "ml" else { return nil }
        self.item = item
        base = item.amount
        isLiquid = false
        countedIn = item.unit
        food = nil
        original = item.nutrients.scaled(by: 1 / item.amount)
    }

    /// One of the user's own foods with no meal about it: `nil` for anybody else's.
    init?(food: FoodModel, userId: String?) {
        guard let userId, food.authorId == userId else { return nil }
        self.init(item: food.mealItem(amount: 100), foods: [food], userId: userId)
    }

    var hasChanges: Bool { !changed.isEmpty }

    func value(of key: NutrientKey) -> Double? { changed[key] ?? original[key] }

    // MARK: - Typing

    mutating func open(_ key: NutrientKey) {
        guard open != key else { return close() }
        open = key
        entry = KeypadEntry(value(of: key) ?? 0, fractionDigits: key == .calories ? 0 : 1)
    }

    mutating func close() {
        open = nil
        entry = nil
    }

    /// Typed back to what it was, it is no change.
    mutating func type(_ entry: KeypadEntry) {
        guard let open else { return }
        self.entry = entry
        let isSame = original[open].map { KeypadEntry($0, fractionDigits: entry.fractionDigits).text == entry.text } ?? false
        changed[open] = isSame ? nil : entry.value
    }

    // MARK: - Read

    /// A label says what is in 100 g or 100 ml, which nothing counted can be read from.
    var hasLabel: Bool { countedIn == nil }

    /// A label measured in the other way, by weight for a drink, would be taken for the wrong amount.
    func canRead(_ label: FoodModel) -> Bool { (label.measurementMethod == .volume) == isLiquid }

    /// Why a label can't be read into it, or `nil` when it can.
    func problem(with label: FoodModel) -> String? {
        guard !canRead(label) else { return nil }
        return isLiquid
            ? String(localized: "That label is by weight, and this is counted in milliliters.")
            : String(localized: "That label is in milliliters, and this is counted by weight.")
    }

    /// Every figure on a label, in 100 g or 100 ml. What it doesn't say stays.
    mutating func read(_ label: FoodModel) {
        close()
        let differ = NutrientKey.allCases.filter { key in
            guard let value = label.nutrients[key] else { return false }
            return abs(value - (original[key] ?? -1)) > 0.05
        }
        for key in differ { changed[key] = label.nutrients[key] }
        fromLabel = differ.count
    }

    // MARK: - Made

    /// The food in the library, with only what was changed another figure.
    func fixedFood(now: Date) -> FoodModel? {
        food.map { $0.with(nutrients: fixed($0.nutrients, per: 1), modified: now) }
    }

    /// The food as a meal has it, at whatever amount.
    func fixed(_ item: MealItemModel) -> MealItemModel {
        let weight = item.resolvedGrams ?? item.resolvedMilliliters ?? 0
        let share = countedIn == nil ? weight / 100 : item.amount
        return MealItemModel(
            itemId: item.itemId,
            sourceType: item.sourceType,
            sourceId: item.sourceId,
            displayName: item.displayName,
            amount: item.amount,
            unit: item.unit,
            resolvedGrams: item.resolvedGrams,
            resolvedMilliliters: item.resolvedMilliliters,
            nutrients: fixed(item.nutrients, per: share)
        )
    }

    private func fixed(_ nutrients: NutrientMap, per share: Double) -> NutrientMap {
        var nutrients = nutrients
        for (key, value) in changed { nutrients[key] = value * share }
        return nutrients
    }
}

private extension FoodModel {
    func with(nutrients: NutrientMap, modified: Date) -> FoodModel {
        FoodModel(
            ingredientId: ingredientId,
            authorId: authorId,
            name: name,
            brandName: brandName,
            description: description,
            measurementMethod: measurementMethod,
            nutrients: nutrients,
            barcode: barcode,
            servingWeight: servingWeight,
            portionSize: portionSize,
            portionName: portionName,
            portionWeight: portionWeight,
            weightPortionSize: weightPortionSize,
            weightPortionName: weightPortionName,
            portionVolume: portionVolume,
            volumePortionSize: volumePortionSize,
            volumePortionName: volumePortionName,
            imageURL: imageURL,
            picture: picture,
            dateCreated: dateCreated,
            dateModified: modified,
            clickCount: clickCount,
            bookmarkCount: bookmarkCount,
            favouriteCount: favouriteCount
        )
    }
}
