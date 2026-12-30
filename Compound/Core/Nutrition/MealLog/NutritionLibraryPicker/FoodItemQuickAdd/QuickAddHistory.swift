//
//  QuickAddHistory.swift
//  Compound
//
//  What a guess can start from: the person's own meals at that time of day. Pure functions.
//

import Foundation

struct QuickAddHistory {
    /// Compound's own choices, not findings.
    static let days = 90
    static let fewestMeals = 5

    struct Size: Identifiable, Equatable {
        enum Name: String, CaseIterable {
            case snack, light, usual, big

            var title: String {
                switch self {
                case .snack: String(localized: "Snack")
                case .light: String(localized: "Light")
                case .usual: String(localized: "Usual")
                case .big: String(localized: "Big")
                }
            }

            fileprivate var share: Double {
                switch self {
                case .snack: 0.1
                case .light: 0.25
                case .usual: 0.5
                case .big: 0.9
                }
            }
        }

        let name: Name
        let calories: Double
        var id: Name { name }
    }

    /// Something quick added by its name before.
    struct Repeat: Identifiable, Equatable {
        let item: MealItemModel
        let times: Int
        var id: String { item.displayName }
        var calories: Double { item.calories ?? 0 }
    }

    /// None without enough meals to say: then the ruler is all there is.
    let sizes: [Size]
    let repeats: [Repeat]
    /// The most eaten at one of these meals. `nil` without enough of them.
    let biggest: Double?

    init(meals: [MealLogModel], at date: Date, calendar: Calendar = .current) {
        let name = MealName(at: date, calendar: calendar)
        let earliest = calendar.date(byAdding: .day, value: -Self.days, to: date) ?? date
        let past = meals.filter { meal in
            meal.date >= earliest && meal.date < date && MealName(at: meal.date, calendar: calendar) == name
        }
        let energies = past.map(\.totalCalories).filter { $0.isFinite && $0 > 0 }.sorted()
        if energies.count >= Self.fewestMeals {
            biggest = energies.last
            sizes = Size.Name.allCases.reduce(into: []) { sizes, name in
                let calories = (Self.quantile(name.share, of: energies) / 10).rounded() * 10
                // Someone who always eats the same has one size, not four of it.
                if calories > (sizes.last?.calories ?? 0) { sizes.append(Size(name: name, calories: calories)) }
            }
        } else {
            biggest = nil
            sizes = []
        }
        repeats = Self.repeats(in: past)
    }

    private static func quantile(_ share: Double, of sorted: [Double]) -> Double {
        let position = Double(sorted.count - 1) * share
        let lower = Int(position)
        let upper = min(lower + 1, sorted.count - 1)
        return sorted[lower] + (sorted[upper] - sorted[lower]) * (position - Double(lower))
    }

    /// Twice or more under one name. A name nobody chose says nothing about what it was.
    private static func repeats(in meals: [MealLogModel]) -> [Repeat] {
        let given = Set((MealName.allCases.map(\.title) + [String(localized: "Quick Add"), String(localized: "Whole Day")]).map { $0.lowercased() })
        var found: [String: Repeat] = [:]
        for item in meals.sorted(by: { $0.date < $1.date }).flatMap(\.items) where item.sourceType == .quickAdd {
            let key = item.displayName.lowercased()
            guard !given.contains(key), (item.calories ?? 0) > 0 else { continue }
            // The newest says how much.
            found[key] = Repeat(item: item, times: (found[key]?.times ?? 0) + 1)
        }
        return found.values
            .filter { $0.times > 1 }
            .sorted { ($0.times, $1.id) > ($1.times, $0.id) }
            .prefix(3)
            .map(\.self)
    }

    /// A meal this much bigger than any before is more likely a zero too many.
    func looksMistyped(_ calories: Double) -> Bool {
        calories > (biggest.map { max($0 * 2, 2_000) } ?? 5_000)
    }
}

/// A standard pour, from the sources of `MethodInfo.quickAdd`.
enum QuickDrink: String, CaseIterable, Identifiable {
    case wine, beer, spirit

    var id: String { rawValue }

    static let alcoholGrams = 14.0

    var calories: Double {
        switch self {
        case .wine: 125
        case .beer: 153
        case .spirit: 97
        }
    }

    var milliliters: Int {
        switch self {
        case .wine: 150
        case .beer: 360
        case .spirit: 45
        }
    }

    var title: String {
        switch self {
        case .wine: String(localized: "Wine")
        case .beer: String(localized: "Beer")
        case .spirit: String(localized: "Spirit")
        }
    }
}
