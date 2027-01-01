//
//  Tray.swift
//  Compound
//
//  What the meal logger offers for a meal, and what a tap does to the plate. Pure functions of what was
//  logged and a day, ported from the React Native app's `nutrition/tray.ts`.
//

import Foundation

enum Tray {

    // What follows is Compound's own choice, not a finding.

    /// How far back what is usual is looked for, so a habit that has ended drops out.
    static let usualDays = 56
    /// A meal of one food is that food, which has a tile of its own.
    static let fewestFoods = 2
    static let mostUsualMeals = 4
    static let mostUsualFoods = 6
    static let mostLately = 8
    /// The most matches of a kind a search lists.
    static let mostMatches = 20

    // MARK: - What is usual

    struct UsualMeal: Identifiable, Equatable {
        /// The same foods are the same meal, whatever their amounts.
        let id: String
        /// As it was last eaten, each food once.
        let items: [MealItemModel]
        var times: Int
    }

    /// The meals of these foods eaten most often under a name in the weeks before a day. The one from the
    /// same day last week is first.
    static func usualMeals(
        _ meals: [MealLogModel],
        name: MealName,
        before day: Date,
        calendar: Calendar = .current
    ) -> [UsualMeal] {
        let before = usualTimes(meals, name: name, before: day, calendar: calendar)
        var usual: [UsualMeal] = []
        for meal in before {
            let items = onceEach(meal.items)
            guard items.count >= fewestFoods else { continue }
            let id = mealKey(items)
            if let known = usual.firstIndex(where: { $0.id == id }) {
                usual[known].times += 1
            } else {
                usual.append(UsualMeal(id: id, items: items, times: 1))
            }
        }
        let lastWeek = calendar.date(byAdding: .day, value: -7, to: day)?.dayKey
        let first = before.first { $0.dayKey == lastWeek }.map { mealKey(onceEach($0.items)) }
        // Those eaten as often stay newest first.
        let ordered = usual.enumerated().sorted { one, other in
            let isFirst = (one.element.id == first, other.element.id == first)
            if isFirst.0 != isFirst.1 { return isFirst.0 }
            if one.element.times != other.element.times { return one.element.times > other.element.times }
            return one.offset < other.offset
        }
        return ordered.prefix(mostUsualMeals).map(\.element)
    }

    /// The keys of the foods eaten most often in the meals of a name, those eaten as often newest first.
    static func usualFoods(
        _ meals: [MealLogModel],
        name: MealName,
        before day: Date,
        calendar: Calendar = .current
    ) -> [String] {
        var order: [String] = []
        var times: [String: Int] = [:]
        for meal in usualTimes(meals, name: name, before: day, calendar: calendar) {
            for item in onceEach(meal.items) {
                if times[item.foodKey] == nil { order.append(item.foodKey) }
                times[item.foodKey, default: 0] += 1
            }
        }
        return order.enumerated().sorted { one, other in
            let counts = (times[one.element] ?? 0, times[other.element] ?? 0)
            return counts.0 == counts.1 ? one.offset < other.offset : counts.0 > counts.1
        }
        .map(\.element)
    }

    /// The meals of a name in the weeks before a day, newest first. A day's total from Apple Health is not a
    /// meal.
    private static func usualTimes(
        _ meals: [MealLogModel],
        name: MealName,
        before day: Date,
        calendar: Calendar
    ) -> [MealLogModel] {
        guard let earliest = calendar.date(byAdding: .day, value: -usualDays, to: day)?.dayKey else { return [] }
        let dayKey = day.dayKey
        return meals
            .filter { meal in
                meal.dayKey < dayKey && meal.dayKey >= earliest && !meal.isHealthKitImport
                    && MealName(at: meal.date, calendar: calendar) == name
            }
            .sorted { $0.date > $1.date }
    }

    private static func mealKey(_ items: [MealItemModel]) -> String {
        items.map(\.foodKey).sorted().joined(separator: "\n")
    }

    /// The two foods a meal is named by, those with the most energy, and the names of the rest.
    struct Names: Equatable {
        let first: String
        let second: String?
        let rest: [String]

        init(_ items: [MealItemModel]) {
            let names = items.enumerated()
                .sorted { one, other in
                    let energy = (one.element.calories ?? 0, other.element.calories ?? 0)
                    return energy.0 == energy.1 ? one.offset < other.offset : energy.0 > energy.1
                }
                .map(\.element.displayName)
            first = names.first ?? ""
            second = names.dropFirst().first
            rest = Array(names.dropFirst(2))
        }

        var title: String {
            guard let second else { return first }
            return String(localized: "\(first) and \(second)")
        }
    }

    // MARK: - The plate

    /// Each food once, with all of it that was there: the logger has one tile for a food.
    static func onceEach(_ items: [MealItemModel]) -> [MealItemModel] {
        items.reduce(into: []) { once, item in
            if let known = once.firstIndex(where: { $0.foodKey == item.foodKey }) {
                once[known] = together(once[known], item)
            } else {
                once.append(item)
            }
        }
    }

    /// In the first one's unit. When nothing says how the two compare, none is made up.
    private static func together(_ item: MealItemModel, _ other: MealItemModel) -> MealItemModel {
        guard item.amount > 0 else { return other }
        let item = item.isEstimate == other.isEstimate ? item : item.marked(asEstimate: true)
        if item.unit == other.unit { return item.with(amount: item.amount + other.amount) }
        let base = item.resolvedGrams ?? item.resolvedMilliliters ?? 0
        let more = other.resolvedGrams ?? other.resolvedMilliliters ?? 0
        guard base > 0 else { return item }
        return item.with(amount: item.amount * (1 + more / base))
    }

    static func onPlate(_ plate: [MealItemModel], _ key: String) -> MealItemModel? {
        plate.first { $0.foodKey == key }
    }

    /// With a food in place of what was there of it, or after the rest.
    static func put(_ item: MealItemModel, on plate: [MealItemModel]) -> [MealItemModel] {
        guard onPlate(plate, item.foodKey) != nil else { return plate + [item] }
        return plate.map { $0.foodKey == item.foodKey ? item : $0 }
    }

    static func without(_ plate: [MealItemModel], _ key: String) -> [MealItemModel] {
        plate.filter { $0.foodKey != key }
    }

    static func isTaken(_ meal: UsualMeal, on plate: [MealItemModel]) -> Bool {
        meal.items.allSatisfy { onPlate(plate, $0.foodKey) != nil }
    }

    /// With a usual meal's foods on it, or off it when they were all there. Another usual meal makes way, but
    /// foods picked by themselves stay.
    static func taking(_ meal: UsualMeal, on plate: [MealItemModel], others: [UsualMeal]) -> [MealItemModel] {
        func off(_ plate: [MealItemModel], _ meal: UsualMeal) -> [MealItemModel] {
            meal.items.reduce(plate) { without($0, $1.foodKey) }
        }
        if isTaken(meal, on: plate) { return off(plate, meal) }
        let kept = others.filter { $0.id != meal.id && isTaken($0, on: plate) }.reduce(plate, off)
        return meal.items.reduce(kept) { left, item in
            // A food picked by itself keeps the amount it has.
            onPlate(left, item.foodKey) == nil ? left + [item.asNewItem()] : left
        }
    }

    // MARK: - Amounts

    /// The next amount up or down: big enough steps to get there in a few taps, small enough to be right.
    static func nudged(_ value: Double, unit: String, isUp: Bool) -> Double {
        let step: Double
        switch unit {
        case "g", "ml":
            // Down from 100 is a step of the amounts under it.
            let from = isUp ? value : value.nextDown
            step = from >= 100 ? 25 : from >= 20 ? 10 : 1
        case "serving":
            step = 0.5
        default:
            step = 1
        }
        return max(0, ((value + (isUp ? step : -step)) * 100).rounded() / 100)
    }
}

extension MealItemModel {
    /// What tells one food or recipe from another, on a plate or in a list.
    var foodKey: String { "\(sourceType.rawValue) \(sourceId)" }

    /// The item with its amount corrected, and everything it holds scaled to it.
    func with(amount newAmount: Double) -> MealItemModel {
        let factor = amount > 0 ? newAmount / amount : 0
        return MealItemModel(
            itemId: itemId,
            sourceType: sourceType,
            sourceId: sourceId,
            displayName: displayName,
            amount: newAmount,
            unit: unit,
            resolvedGrams: resolvedGrams.map { $0 * factor },
            resolvedMilliliters: resolvedMilliliters.map { $0 * factor },
            nutrients: nutrients.scaled(by: factor),
            isEstimate: isEstimate
        )
    }

    /// With or without the mark of an AI's estimate.
    func marked(asEstimate isEstimate: Bool) -> MealItemModel {
        MealItemModel(
            itemId: itemId,
            sourceType: sourceType,
            sourceId: sourceId,
            displayName: displayName,
            amount: amount,
            unit: unit,
            resolvedGrams: resolvedGrams,
            resolvedMilliliters: resolvedMilliliters,
            nutrients: nutrients,
            isEstimate: isEstimate ? true : nil
        )
    }

    /// The same food as an item of another meal.
    func asNewItem() -> MealItemModel {
        MealItemModel(
            itemId: UUID().uuidString,
            sourceType: sourceType,
            sourceId: sourceId,
            displayName: displayName,
            amount: amount,
            unit: unit,
            resolvedGrams: resolvedGrams,
            resolvedMilliliters: resolvedMilliliters,
            nutrients: nutrients,
            isEstimate: isEstimate
        )
    }
}

extension RecentPick {
    /// The key its item has on a plate.
    var foodKey: String {
        switch self {
        case .food(let food): return "\(MealItemSourceType.ingredient.rawValue) \(food.ingredientId)"
        case .recipe(let recipe): return "\(MealItemSourceType.recipe.rawValue) \(recipe.recipeId)"
        }
    }

    /// As much of it as an item has, with the figures it has now.
    func again(_ item: MealItemModel) -> MealItemModel {
        switch self {
        case .food(let food): return food.again(item)
        case .recipe(let recipe): return recipe.mealItem(servings: item.amount)
        }
    }

    /// At the amount it was last logged at, or its portion.
    func item(lastLoggedIn meals: [MealLogModel]) -> MealItemModel {
        switch self {
        case .food(let food): return food.quickAddItem(lastLoggedIn: meals)
        case .recipe(let recipe): return recipe.quickAddItem(lastLoggedIn: meals)
        }
    }
}
