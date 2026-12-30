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
    private(set) var value: Double
    /// What is in the field. It follows `value`, except while someone types.
    private(set) var text: String

    init(item: MealItemModel, food: FoodModel?, usual: MealItemModel?) {
        original = item
        self.food = food
        self.usual = usual
        let counted = food?.servingUnits ?? []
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
    }

    var key: String { original.foodKey }
    var unitName: String { unit?.name ?? base }

    /// The food at the amount as it stands: worked out again in another unit, else the one there scaled.
    var item: MealItemModel {
        guard unitName != original.unit, let food else { return original.with(amount: value) }
        return food.mealItem(amount: value, unit: unit)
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
        set(unit == nil ? NutritionScaling.rounded(quantity) : 1)
    }

    mutating func useUsual() {
        guard let usual else { return }
        unit = units.first { $0.name == usual.unit }
        set(usual.amount)
    }

    private mutating func set(_ newValue: Double) {
        value = newValue
        text = Self.text(newValue)
    }

    private static func text(_ value: Double) -> String {
        value.formatted(.number.precision(.fractionLength(0...2)).grouping(.never))
    }
}
