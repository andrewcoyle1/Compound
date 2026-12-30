//
//  FoodMove.swift
//  Compound
//
//  Where one food of a logged meal goes instead. Pure functions.
//

import Foundation

struct FoodMove: Equatable {
    enum Place: Hashable {
        case meal(String)
        case newMeal
        case otherDay(Date)
    }

    let item: MealItemModel
    /// The meal it is in, as it is logged.
    let source: MealLogModel
    var place: Place?

    /// The day's other meals, first the one nearest in time. A day's total from Apple Health isn't one.
    static func meals(near source: MealLogModel, in meals: [MealLogModel]) -> [MealLogModel] {
        meals
            .filter { $0.dayKey == source.dayKey && $0.mealId != source.mealId && !$0.isHealthKitImport }
            .sorted { abs($0.date.timeIntervalSince(source.date)) < abs($1.date.timeIntervalSince(source.date)) }
    }

    /// The meal left behind. Nothing else about it changes, whatever else is waiting for Save.
    var left: MealLogModel {
        var meal = source
        meal.items.removeAll { $0.itemId == item.itemId }
        return meal
    }

    /// The meal with the food in it. On another day it joins the meal of its hour, as a food logged there would.
    func target(in meals: [MealLogModel], now: Date) -> MealLogModel? {
        switch place {
        case nil:
            return nil
        case .meal(let id):
            guard var meal = meals.first(where: { $0.mealId == id }) else { return nil }
            meal.items.append(item.asNewItem())
            return meal
        case .newMeal:
            return MealLogModel(authorId: source.authorId, dayKey: now.dayKey, date: now, items: [item.asNewItem()])
        case .otherDay(let date):
            let others = meals.filter { $0.mealId != source.mealId }
            return MealPlace(at: date, in: others).meal(adding: item, authorId: source.authorId)
        }
    }

    /// Moved within its day at the amount it is logged at, the day comes to what it did.
    func keepsDay(_ target: MealLogModel) -> Bool {
        target.dayKey == source.dayKey && source.items.contains(item)
    }
}
