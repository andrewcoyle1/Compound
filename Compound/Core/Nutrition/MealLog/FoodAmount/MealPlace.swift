//
//  MealPlace.swift
//  Compound
//

import Foundation

/// Which meal a food logged by itself goes in: the one of its hour, when that is logged already, or a new one.
struct MealPlace {
    let date: Date
    let joining: MealLogModel?

    /// Two snacks are two meals. Two lunches on one day are one, which is Compound's own choice.
    init(at date: Date, in meals: [MealLogModel]) {
        self.date = date
        let name = MealName(at: date)
        joining = name == .snack ? nil : meals
            .filter { $0.dayKey == date.dayKey && !$0.isHealthKitImport && MealName(at: $0.date) == name }
            .max { $0.date < $1.date }
    }

    var name: MealName { MealName(at: date) }

    /// The meal with the food in it. One that is logged keeps everything else it has, its hour included.
    func meal(adding item: MealItemModel, authorId: String) -> MealLogModel {
        guard var meal = joining else {
            return MealLogModel(authorId: authorId, dayKey: date.dayKey, date: date, items: [item.asNewItem()])
        }
        meal.items.append(item.asNewItem())
        return meal
    }
}
