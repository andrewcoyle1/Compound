//
//  AmountUnit.swift
//  Compound
//
//  How an amount of food is counted, written and set on a ruler. Pure functions.
//

import Foundation

/// What an amount can be counted in.
enum AmountUnit: Hashable {
    /// Grams, milliliters, or the one unit it was logged in: "g", "ml", "serving".
    case base(String)
    /// The same weight or volume, read in ounces.
    case ounces
    /// A piece of it: "slice".
    case serving(String)

    /// An avoirdupois ounce in grams, and a US fluid ounce in milliliters. Both are exact by definition, but
    /// for the last digits of the second.
    static let gramsInOunce = 28.349523125
    static let millilitersInFluidOunce = 29.5735295625
}

extension AmountEdit {
    var isWeighed: Bool { base == "g" || base == "ml" }
    private var inOunce: Double { base == "ml" ? AmountUnit.millilitersInFluidOunce : AmountUnit.gramsInOunce }

    var choice: AmountUnit {
        if let unit { return .serving(unit.name) }
        return isImperial ? .ounces : .base(base)
    }

    var choices: [AmountUnit] {
        weighed + units.map { .serving($0.name) }
    }

    private var weighed: [AmountUnit] {
        guard isWeighed else { return [.base(base)] }
        switch system {
        case .both: return [.base(base), .ounces]
        case .metric: return [.base(base)]
        case .imperial: return [.ounces]
        }
    }

    func title(of choice: AmountUnit) -> String {
        switch choice {
        case .base("g"): String(localized: "Grams")
        case .base("ml"): String(localized: "Milliliters")
        case .base("serving"): String(localized: "Servings")
        case .serving("tbsp"): String(localized: "Tablespoons")
        case .serving("tsp"): String(localized: "Teaspoons")
        case .serving("cup"): String(localized: "Cups")
        case .base(let name), .serving(let name): name.prefix(1).uppercased() + name.dropFirst()
        case .ounces where base == "ml": String(localized: "Fluid Ounces")
        case .ounces: String(localized: "Ounces")
        }
    }

    // MARK: - As it is shown

    /// The amount in the unit it is read in.
    var shown: Double { isImperial ? value / inOunce : value }

    mutating func show(_ amount: Double) {
        let quantity = isImperial ? (amount * inOunce * 100).rounded() / 100 : amount
        set(quantity)
    }

    var shownUnit: String {
        if isImperial { return base == "ml" ? "fl oz" : "oz" }
        return AmountFigure.unit(unitName, count: value)
    }

    /// Pieces and servings are written in halves and quarters, weights in decimals.
    var isInParts: Bool { !(isWeighed && unit == nil) }

    var figure: String { AmountFigure.text(shown, isInParts: isInParts) }

    /// Another item's amount as this one is read: "150 g", "5.3 oz".
    func text(of item: MealItemModel) -> String {
        guard isImperial, item.unit == base else { return AmountFigure.text(of: item) }
        return "\(AmountFigure.text(item.amount / inOunce, isInParts: false)) \(shownUnit)"
    }

    /// Where another item's amount is on this one's ruler, when both can be counted the same way.
    func position(of item: MealItemModel) -> Double? {
        if item.unit == unitName { return isImperial ? item.amount / inOunce : item.amount }
        guard let quantity = item.resolvedGrams ?? item.resolvedMilliliters else { return nil }
        if let unit { return unit.grams > 0 ? quantity / unit.grams : nil }
        guard isWeighed else { return nil }
        return isImperial ? quantity / inOunce : quantity
    }

    // MARK: - The ruler

    // The steps are Compound's own choice, not a finding.

    /// A gram at a time for oil and creatine, five for chicken, a half for eggs, a quarter for servings.
    /// `around` is the largest amount it has to reach, so a kilo and a half still fits.
    func scale(around amounts: [Double]) -> RulerScale {
        let largest = amounts.filter(\.isFinite).max() ?? 0
        guard !isInParts else {
            let isServing = unitName == "serving"
            return RulerScale(range: 0...max(20, (largest * 2).rounded(.up)), step: isServing ? 0.25 : 0.5, marksPerNumber: isServing ? 4 : 2)
        }
        if isImperial {
            return RulerScale(range: 0...max(70, (largest * 2).rounded(.up)), step: 0.25, marksPerNumber: 4)
        }
        if largest < 30 { return RulerScale(range: 0...100, step: 1, marksPerNumber: 5) }
        return RulerScale(range: 0...max(2_000, (largest / 1_000).rounded(.up) * 2_000), step: 5, marksPerNumber: 10)
    }
}

/// An amount in words: "1½ servings", "180 g".
enum AmountFigure {
    private static let parts: [(value: Double, sign: String)] = [
        (0.25, "¼"), (1 / 3, "⅓"), (0.5, "½"), (2 / 3, "⅔"), (0.75, "¾")
    ]

    static func text(_ value: Double, isInParts: Bool, locale: Locale = .autoupdatingCurrent) -> String {
        let whole = value.rounded(.down)
        if isInParts, value.isFinite, let part = parts.first(where: { abs($0.value - (value - whole)) < 0.005 }) {
            return whole > 0 ? whole.formatted(.number.locale(locale)) + part.sign : part.sign
        }
        // A tenth of a gram is as near as a kitchen scale gets.
        return value.formatted(.number.precision(.fractionLength(0...(isInParts ? 2 : 1))).locale(locale))
    }

    static func text(of item: MealItemModel) -> String {
        let isWeighed = item.unit == "g" || item.unit == "ml"
        return "\(text(item.amount, isInParts: !isWeighed)) \(unit(item.unit, count: item.amount))"
    }

    /// Servings, spoons and cups are Compound's own words. A food's other units are named by whoever made it.
    static func unit(_ name: String, count: Double) -> String {
        switch name {
        case "tbsp": return String(localized: "tbsp")
        case "tsp": return String(localized: "tsp")
        case "cup": return count > 0 && count <= 1 ? String(localized: "cup") : String(localized: "cups")
        case "unit": return count > 0 && count <= 1 ? String(localized: "unit") : String(localized: "units")
        case "serving": break
        default: return name
        }
        return count > 0 && count <= 1 ? String(localized: "serving") : String(localized: "servings")
    }
}

extension AmountEdit {
    /// The logged amount as this is read, which its ruler has to reach.
    var originalShown: Double? { position(of: original) }
    /// The amount as it stands, when it is past the ruler: only typing gets there.
    var typedShown: Double? {
        let reach = scale(around: [originalShown ?? 0]).range.upperBound
        return shown > reach ? shown : nil
    }

    /// One mark of the ruler, for the largest text and its buttons.
    mutating func step(by marks: Int) {
        let scale = scale(around: [originalShown ?? 0, typedShown ?? 0])
        show(scale.value(at: scale.mark(for: shown) + marks))
    }

    /// Another item's amount, in its own unit when this can be counted in it.
    mutating func use(_ item: MealItemModel) {
        guard item.unit != unitName else { return set(item.amount) }
        if item.unit == base {
            count(as: .base(base))
            set(item.amount)
        } else if units.contains(where: { $0.name == item.unit }) {
            count(as: .serving(item.unit))
            set(item.amount)
        } else if let position = position(of: item) {
            show(position)
        }
    }
}
