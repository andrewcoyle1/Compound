//
//  LogsFood.swift
//  Compound
//

import Foundation

/// Logs a food or a recipe with one tap, at the amount shown beside it.
@MainActor
protocol LogsFoodInteractor: GlobalInteractor {
    var currentUser: UserModel? { get }
    var userMeals: [MealLogModel] { get }
    func addMeal(_ meal: MealLogModel) async throws
}

extension LogsFoodInteractor {
    /// Into the meal of this hour, or a new one. `nil` when nobody is signed in.
    @discardableResult
    func logNow(_ item: MealItemModel, at date: Date = .now) async throws -> MealPlace? {
        guard let userId = currentUser?.userId else { return nil }
        let place = MealPlace(at: date, in: userMeals)
        try await addMeal(place.meal(adding: item, authorId: userId))
        playHaptic(option: .success)
        showAppToast(AppToast(
            style: .success,
            message: String(localized: "\(item.displayName) logged in \(place.name.title).")
        ))
        return place
    }
}

/// How often each food and recipe was logged, and how much of it the last time. Worked out once for a whole
/// list: asking it of each food reads every meal again.
struct LoggedBefore {
    private(set) var times: [String: Int] = [:]
    private var last: [String: MealItemModel] = [:]

    init(meals: [MealLogModel] = []) {
        for meal in meals.sorted(by: { $0.date < $1.date }) {
            for item in meal.items where item.sourceType == .ingredient || item.sourceType == .recipe {
                last[item.foodKey] = item
            }
            for key in Set(meal.items.map(\.foodKey)) { times[key, default: 0] += 1 }
        }
    }

    /// A food or a recipe at the amount it was last logged at, with the figures it has now.
    func item(of pick: RecentPick) -> MealItemModel {
        let last = last[pick.foodKey]
        switch pick {
        case .food(let food):
            guard let last, last.amount > 0 else { return food.mealItem(amount: food.defaultPortion.amount, unit: food.defaultPortion.unit) }
            return food.mealItem(amount: last.amount, unit: food.servingUnits.first { $0.name == last.unit })
        case .recipe(let recipe):
            return recipe.mealItem(servings: last.map(\.amount).flatMap { $0 > 0 ? $0 : nil } ?? 1)
        }
    }
}
