//
//  AmountEdit.swift
//  Compound
//

import Foundation

/// How much of a food was eaten, while it is being typed in the foot of the meal logger.
struct AmountEdit {
    /// The food as it was on the plate when this began. Every amount is worked out from it, so typing
    /// through "0" loses nothing.
    let original: MealItemModel
    /// The food in the library, when it is one, for its figures in another unit.
    let food: FoodModel?
    /// The amount it is usually logged at, to go back to.
    let usual: MealItemModel?
    /// The serving units it can be counted in besides `base`.
    let units: [ServingUnit]
    /// Grams or milliliters, or the one unit the item is counted in.
    let base: String

    private(set) var unit: ServingUnit?
    let system: FoodUnits.System
    /// Read in ounces. What is stored stays grams or milliliters, which every version of the app knows.
    private(set) var isImperial = false
    private(set) var value: Double
    /// What is in the field. It follows `value`, except while someone types.
    private(set) var text: String

    /// - Parameter current: the amount it has been changed to since, to carry on from.
    init(item: MealItemModel, food: FoodModel?, usual: MealItemModel?, current: MealItemModel? = nil, read: FoodUnits = .saved()) {
        original = item
        system = read.system
        self.food = food
        self.usual = usual
        let counted = food?.countingUnits(read) ?? []
        if let food, item.unit == food.loggedUnitLabel || counted.contains(where: { $0.name == item.unit }) {
            units = counted
            base = food.loggedUnitLabel
            unit = counted.first { $0.name == item.unit }
        } else {
            // A unit the food has since lost is all it can be counted in: 3 slices are not 3 g.
            units = []
            base = item.unit
        }
        value = item.amount
        text = Self.text(item.amount)
        if let current, current.unit == base || units.contains(where: { $0.name == current.unit }) {
            unit = units.first { $0.name == current.unit }
            set(current.amount)
        }
        isImperial = unit == nil && isWeighed && read.opensInOunces(item.foodKey)
    }

    var key: String { original.foodKey }
    var unitName: String { unit?.name ?? base }

    /// The food at the amount as it stands, scaled from the one there. So a meal keeps the figures it was
    /// logged with, in whatever unit it is counted, even once the food's own have been changed.
    var item: MealItemModel {
        guard unitName != original.unit, let food else {
            return original.with(amount: value).marked(asEstimate: isStillEstimate)
        }
        let quantity = NutritionScaling.baseAmount(value, in: unit)
        let item = food.mealItem(amount: value, unit: unit)
        let logged = original.resolvedGrams ?? original.resolvedMilliliters ?? 0
        return MealItemModel(
            itemId: original.itemId,
            sourceType: item.sourceType,
            sourceId: item.sourceId,
            displayName: original.displayName,
            amount: item.amount,
            unit: item.unit,
            resolvedGrams: item.resolvedGrams,
            resolvedMilliliters: item.resolvedMilliliters,
            nutrients: logged > 0 ? original.nutrients.scaled(by: quantity / logged) : item.nutrients,
            isEstimate: isStillEstimate ? true : nil
        )
    }

    /// An AI's amount of a food of the user's own is no longer a guess once they have set it. One of a food
    /// that isn't in their library still has the AI's figures.
    private var isStillEstimate: Bool {
        guard original.isEstimate == true else { return false }
        return food == nil || (unitName == original.unit && value == original.amount)
    }

    var isUsual: Bool {
        guard let usual else { return true }
        return usual.unit == unitName && usual.amount == value
    }

    mutating func type(_ typed: String) {
        text = typed
        value = .enteredAmount(typed)
    }

    mutating func nudge(isUp: Bool) {
        set(Tray.nudged(value, unit: unitName, isUp: isUp))
    }

    /// One of a serving unit, or the same quantity in grams or milliliters.
    mutating func count(in name: String) {
        guard name != unitName else { return }
        let quantity = NutritionScaling.baseAmount(value, in: unit)
        unit = units.first { $0.name == name }
        isImperial = unit == nil && isWeighed && system == .imperial
        set(unit == nil ? NutritionScaling.rounded(quantity) : 1)
    }

    mutating func useUsual() {
        guard let usual else { return }
        unit = units.first { $0.name == usual.unit }
        isImperial = isImperial && unit == nil
        set(usual.amount)
    }

    /// An amount in the unit it is counted in.
    mutating func set(_ newValue: Double) {
        value = newValue
        text = Self.text(newValue)
    }

    /// Counts it as another choice, at the same quantity of food: a whole number of halves of a piece.
    mutating func count(as choice: AmountUnit) {
        guard choice != self.choice else { return }
        let quantity = NutritionScaling.baseAmount(value, in: unit)
        isImperial = choice == .ounces
        switch choice {
        case .base, .ounces:
            unit = nil
            set(NutritionScaling.rounded(quantity))
        case .serving(let name):
            guard let serving = units.first(where: { $0.name == name }), serving.grams > 0 else { return }
            unit = serving
            set(quantity > 0 ? max(0.5, (quantity / serving.grams * 2).rounded() / 2) : 0)
        }
    }

    private static func text(_ value: Double) -> String {
        value.formatted(.number.precision(.fractionLength(0...2)).grouping(.never))
    }
}
