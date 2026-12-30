//
//  MealTwin.swift
//  Compound
//
//  Two meals that look like one logged twice: the same foods minutes apart, or a quick add and then the
//  real food. How near is near enough is Compound's own choice, and the app only asks.
//

import Foundation

struct MealTwin: Identifiable, Equatable {
    enum Kind { case sameFoods, quickAdd }

    let first: MealLogModel
    let second: MealLogModel
    let kind: Kind

    var id: String { "\(first.mealId)|\(second.mealId)" }

    /// The one to take off: the copy, or the guess.
    var extra: MealLogModel { kind == .quickAdd && Self.isQuickAdd(first) ? first : second }

    static let sameFoodsWithin: TimeInterval = 15 * 60
    static let quickAddWithin: TimeInterval = 90 * 60
    /// How far a guess can be from the food it stood for.
    static let guessTolerance = 0.15

    /// In the order they were eaten.
    static func all(in meals: [MealLogModel]) -> [MealTwin] {
        let ordered = meals.filter { !$0.isHealthKitImport && !$0.items.isEmpty }.sorted { $0.date < $1.date }
        return ordered.indices.flatMap { index in
            ordered[(index + 1)...].compactMap { make(ordered[index], $0) }
        }
    }

    private static func make(_ first: MealLogModel, _ second: MealLogModel) -> MealTwin? {
        let apart = second.date.timeIntervalSince(first.date)
        if apart <= sameFoodsWithin, foods(of: first) == foods(of: second) {
            return MealTwin(first: first, second: second, kind: .sameFoods)
        }
        let biggest = max(first.totalCalories, second.totalCalories)
        guard apart <= quickAddWithin, isQuickAdd(first) != isQuickAdd(second), biggest > 0,
              abs(first.totalCalories - second.totalCalories) <= biggest * guessTolerance else { return nil }
        return MealTwin(first: first, second: second, kind: .quickAdd)
    }

    private static func isQuickAdd(_ meal: MealLogModel) -> Bool { meal.items.allSatisfy { $0.sourceType == .quickAdd } }

    /// A quick add has an id of its own each time, so it goes by its name.
    private static func foods(of meal: MealLogModel) -> [String] {
        meal.items.map { item in
            let food = item.sourceType == .quickAdd ? "\(item.displayName) \(item.calories ?? 0)" : item.sourceId
            return "\(food) \(item.amount) \(item.unit)"
        }
        .sorted()
    }
}
