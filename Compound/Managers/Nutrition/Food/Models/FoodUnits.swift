//
//  FoodUnits.swift
//  Compound
//
//  How this person reads amounts of food. Kept on the device: what is logged is always grams or milliliters
//  as well, so another phone, or an older app, loses nothing.
//

import Foundation

struct FoodUnits: Codable, Equatable {
    enum System: String, Codable, CaseIterable {
        case both, metric, imperial
    }

    /// How much a cup holds. A label's cup in the US is 240 ml by regulation; a metric cup is 250.
    enum Cup: String, Codable, CaseIterable {
        case american, metric

        var milliliters: Double { self == .american ? 240 : 250 }
    }

    var system: System = .both
    var cup: Cup = .american
    /// The foods last read in ounces. Every other unit is on what was logged.
    private(set) var inOunces: Set<String> = []

    static let key = "food_units"

    static func saved(in defaults: UserDefaults = .standard) -> FoodUnits {
        // Silent: nothing saved, or nothing that can be read, is how it starts.
        defaults.data(forKey: key).flatMap { try? JSONDecoder().decode(FoodUnits.self, from: $0) } ?? FoodUnits()
    }

    func save(in defaults: UserDefaults = .standard) {
        // Silent: three plain values always encode.
        guard let data = try? JSONEncoder().encode(self) else { return }
        defaults.set(data, forKey: Self.key)
    }

    /// Whether a food's weight or volume opens in ounces.
    func opensInOunces(_ foodKey: String) -> Bool {
        switch system {
        case .both: inOunces.contains(foodKey)
        case .metric: false
        case .imperial: true
        }
    }

    /// A food opens the way it was read last.
    static func remember(_ edit: AmountEdit, in defaults: UserDefaults = .standard) {
        var units = saved(in: defaults)
        guard units.system == .both, edit.unit == nil, units.inOunces.contains(edit.key) != edit.isImperial else { return }
        if edit.isImperial { units.inOunces.insert(edit.key) } else { units.inOunces.remove(edit.key) }
        units.save(in: defaults)
    }
}

extension ServingUnit {
    /// A tablespoon on a label is 15 ml and a teaspoon 5, in the US and metric alike.
    static let tablespoon = ServingUnit(name: "tbsp", grams: 15)
    static let teaspoon = ServingUnit(name: "tsp", grams: 5)
}

extension FoodModel {
    /// Everything it can be counted in besides grams or milliliters: its own portions first, and spoons and
    /// cups for what is poured. How much a cup of something solid weighs is only known when the food says.
    func countingUnits(_ units: FoodUnits = .saved()) -> [ServingUnit] {
        guard measurementMethod == .volume else { return servingUnits }
        let own = servingUnits
        let kitchen = [ServingUnit.tablespoon, .teaspoon, ServingUnit(name: "cup", grams: units.cup.milliliters)]
        return own + kitchen.filter { unit in !own.contains { $0.name == unit.name } }
    }

    /// Poured by the spoon. The line is Compound's own choice: only oils are that much fat.
    var isOil: Bool { measurementMethod == .volume && (fatTotal ?? 0) >= 80 }

    /// This food once more, as it was logged. In a unit it has since lost, that is the same quantity of it.
    func again(_ last: MealItemModel) -> MealItemModel {
        if last.unit == loggedUnitLabel { return mealItem(amount: last.amount) }
        if let unit = countingUnits().first(where: { $0.name == last.unit }) { return mealItem(amount: last.amount, unit: unit) }
        return mealItem(amount: last.resolvedGrams ?? last.resolvedMilliliters ?? last.amount)
    }
}
