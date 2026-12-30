//
//  CookedPair.swift
//  Compound
//

import Foundation

/// A food weighed raw or cooked. Cooking changes its weight by a different amount each time, so one is never
/// worked out from the other: this only finds the other one in the library.
enum CookedPair {
    enum State: Hashable, CaseIterable {
        case cooked
        case raw

        var title: String {
            switch self {
            case .cooked: String(localized: "Cooked")
            case .raw: String(localized: "Raw")
            }
        }
    }

    private static let raw: Set<String> = ["raw", "uncooked", "crudo", "cruda", "crudos", "crudas"]
    private static let cooked: Set<String> = ["cooked", "cocido", "cocida", "cocidos", "cocidas"]

    static func state(of food: FoodModel) -> State? {
        let words = Set(words(of: food))
        let isRaw = !words.isDisjoint(with: raw)
        let isCooked = !words.isDisjoint(with: cooked)
        guard isRaw != isCooked else { return nil }
        return isRaw ? .raw : .cooked
    }

    /// The same food in the other state: every other word of its name and description is the same.
    static func counterpart(of food: FoodModel, in foods: [FoodModel]) -> FoodModel? {
        guard let state = state(of: food) else { return nil }
        let rest = otherWords(of: food)
        return foods.first {
            $0.ingredientId != food.ingredientId
                && $0.measurementMethod == food.measurementMethod
                && Self.state(of: $0).map { $0 != state } == true
                && otherWords(of: $0) == rest
        }
    }

    private static func otherWords(of food: FoodModel) -> [String] {
        words(of: food).filter { !raw.contains($0) && !cooked.contains($0) }
    }

    private static func words(of food: FoodModel) -> [String] {
        [food.name, food.brandName ?? "", food.description ?? ""]
            .joined(separator: " ")
            .lowercased()
            .components(separatedBy: CharacterSet.alphanumerics.inverted)
            .filter { !$0.isEmpty }
    }
}
