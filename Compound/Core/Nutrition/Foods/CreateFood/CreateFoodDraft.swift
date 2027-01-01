//
//  CreateFoodDraft.swift
//  Compound
//

import Foundation

/// A food as its label is being copied. The figures stay as they are typed, for the amount the label gives
/// them for; only the food made from them is per 100 g or 100 ml, which is what is stored.
struct CreateFoodDraft {
    /// What the label's figures are for.
    enum Basis: Hashable, CaseIterable {
        case hundredGrams, hundredMilliliters, portion

        var title: String {
            switch self {
            case .hundredGrams: "100 g"
            case .hundredMilliliters: "100 ml"
            case .portion: String(localized: "One Portion")
            }
        }
    }

    static let kilojoulesPerKilocalorie = 4.184

    var name = ""
    var brandName = ""
    var barcode: String?
    /// One of the app's drawings, in place of a photo.
    var picture: FoodPicture?
    var basis: Basis = .hundredGrams
    /// "bar", "slice". Nothing is a portion.
    var portionName = ""
    /// Grams or milliliters in one portion.
    var portionAmount: Double?
    var isPortionLiquid = false
    var energyUnit: EnergyUnit = .kcal
    /// Kilocalories or kilojoules, as `energyUnit` says.
    var energy: Double?
    /// Every figure but the energy. One left blank is not in it: that is not known, and not zero.
    var nutrients = NutrientMap()
    /// The food being changed, or `nil` for a new one.
    private(set) var original: FoodModel?

    init(name: String = "", brandName: String = "", barcode: String? = nil) {
        self.name = name
        self.brandName = brandName
        self.barcode = barcode
    }

    /// What a photographed label said, per 100 g or 100 ml.
    init(label: FoodModel) {
        name = label.name
        brandName = label.brandName ?? ""
        barcode = label.barcode
        basis = label.measurementMethod == .volume ? .hundredMilliliters : .hundredGrams
        nutrients = label.nutrients
        energy = label.calories
        nutrients[.calories] = nil
    }

    /// A food of one's own, to be changed. It opens as it is stored, in 100 g or 100 ml.
    init(editing food: FoodModel) {
        original = food
        name = food.name
        brandName = food.brandName ?? ""
        barcode = food.barcode
        picture = food.chosenPicture
        isPortionLiquid = food.measurementMethod == .volume
        basis = isPortionLiquid ? .hundredMilliliters : .hundredGrams
        nutrients = food.nutrients
        energy = food.calories
        nutrients[.calories] = nil
        if let portion = StoredPortion(food) {
            portionName = portion.name
            portionAmount = portion.amount
        }
    }

    var isLiquid: Bool { basis == .hundredMilliliters || (basis == .portion && isPortionLiquid) }

    /// What the figures are for, as it reads after "in": "100 g", "1 bar".
    var basisAmount: String { basis == .portion ? "1 \(unitName)" : basis.title }

    private var unitName: String {
        trimmed(portionName).isEmpty ? String(localized: "portion") : trimmed(portionName)
    }

    var kilocalories: Double? {
        energyUnit == .kjoule ? energy.map { $0 / Self.kilojoulesPerKilocalorie } : energy
    }

    /// Changes the unit and keeps the energy.
    mutating func read(in unit: EnergyUnit) {
        guard unit != energyUnit else { return }
        energy = energy.map { value in
            let changed = unit == .kjoule ? value * Self.kilojoulesPerKilocalorie : value / Self.kilojoulesPerKilocalorie
            // A saved food's energy isn't changed by looking at it in the other unit.
            return original == nil ? changed.rounded() : changed
        }
        energyUnit = unit
    }

    /// The figures beyond the four on the screen that have been filled in.
    var extraCount: Int {
        nutrients.count { !Self.mainKeys.contains($0.key) }
    }

    static let mainKeys: Set<NutrientKey> = [.calories, .protein, .carbs, .fatTotal]

    /// A new food has some. A saved one can have none, as water does.
    var hasEnergy: Bool { original == nil ? (energy ?? 0) > 0 : energy != nil }

    /// Energy is the one figure every food has, and a portion's figures mean nothing without its size.
    var isComplete: Bool {
        !trimmed(name).isEmpty && hasEnergy && !needsPortion
    }

    /// One portion is named, or the figures are for it, and nothing says how much it is. A saved food's portion
    /// is on the page whatever its figures are for.
    private var needsPortion: Bool {
        (basis == .portion || (original != nil && !trimmed(portionName).isEmpty)) && (portionAmount ?? 0) <= 0
    }

    var isEmpty: Bool {
        trimmed(name).isEmpty && trimmed(brandName).isEmpty && barcode == nil && picture == nil && energy == nil
            && !nutrients.contains { _ in true } && portionAmount == nil && trimmed(portionName).isEmpty
    }

    /// `nil` until it is complete.
    func food(authorId: String) -> FoodModel? {
        guard isComplete else { return nil }
        if let original { return changed(original) }
        var figures = nutrients
        figures[.calories] = kilocalories
        let portion = basis == .portion ? portionAmount : nil
        if let portion { figures = figures.mapValues { $0 * 100 / portion } }
        let grams = isLiquid ? nil : portion
        let milliliters = isLiquid ? portion : nil
        return FoodModel(
            authorId: authorId,
            name: trimmed(name),
            brandName: trimmed(brandName).isEmpty ? nil : trimmed(brandName),
            measurementMethod: isLiquid ? .volume : .weight,
            nutrients: figures,
            barcode: barcode,
            servingWeight: grams,
            portionSize: grams == nil ? nil : 1,
            portionName: grams == nil ? nil : unitName,
            portionVolume: milliliters,
            volumePortionSize: milliliters == nil ? nil : 1,
            volumePortionName: milliliters == nil ? nil : unitName,
            picture: picture?.rawValue
        )
    }

    private func trimmed(_ text: String) -> String { text.trimmingCharacters(in: .whitespacesAndNewlines) }
}

// MARK: - Changing a saved food

extension CreateFoodDraft {
    /// The same food, with its figures shown for another amount. Going between grams and milliliters keeps the
    /// numbers: that corrects what they are for.
    mutating func show(for basis: Basis) {
        guard basis != self.basis else { return }
        let factor: Double
        switch (self.basis, basis) {
        case (.portion, _): factor = (portionAmount ?? 0) > 0 ? 100 / (portionAmount ?? 100) : 1
        case (_, .portion): factor = (portionAmount ?? 0) > 0 ? (portionAmount ?? 100) / 100 : 1
        default: factor = 1
        }
        energy = energy.map { $0 * factor }
        nutrients = nutrients.scaled(by: factor)
        self.basis = basis
        if basis != .portion { isPortionLiquid = basis == .hundredMilliliters }
    }

    /// What a label says over what was there, all in 100 g or 100 ml. What it leaves out stays, unless it
    /// measures the food the other way: then the old figures are for something else.
    mutating func read(_ label: FoodModel) {
        show(for: isLiquid ? .hundredMilliliters : .hundredGrams)
        read(in: .kcal)
        let basis: Basis = label.measurementMethod == .volume ? .hundredMilliliters : .hundredGrams
        if basis != self.basis {
            show(for: basis)
            nutrients = NutrientMap()
            energy = nil
        }
        for (key, value) in label.nutrients where key != .calories { nutrients[key] = value }
        energy = label.calories ?? energy
    }

    /// Whether saving would change nothing. Figures are compared in 100 g, so that looking at them for a
    /// portion is no change.
    func isSame(as other: CreateFoodDraft) -> Bool {
        trimmed(name) == trimmed(other.name) && trimmed(brandName) == trimmed(other.brandName)
            && barcode == other.barcode && picture == other.picture
            && isLiquid == other.isLiquid && hasSamePortion(as: other)
            && NutrientKey.allCases.allSatisfy { Self.isSame(perHundred[$0], other.perHundred[$0]) }
    }

    private func hasSamePortion(as other: CreateFoodDraft) -> Bool {
        trimmed(portionName) == trimmed(other.portionName) && Self.isSame(portionAmount, other.portionAmount)
    }

    private var perHundred: NutrientMap {
        var figures = nutrients
        figures[.calories] = kilocalories
        guard basis == .portion, let portionAmount, portionAmount > 0 else { return figures }
        return figures.scaled(by: 100 / portionAmount)
    }

    /// Changing what a figure is shown for and back leaves it a hair off.
    private static func isSame(_ one: Double?, _ other: Double?) -> Bool {
        guard let one, let other else { return one == nil && other == nil }
        return abs(one - other) <= 1e-6 * max(1, abs(other))
    }

    /// Everything the page doesn't show stays as it was stored, and so does each figure left alone.
    private func changed(_ food: FoodModel) -> FoodModel {
        let before = CreateFoodDraft(editing: food)
        var figures = perHundred
        for (key, value) in food.nutrients where Self.isSame(figures[key], value) { figures[key] = value }
        var portions = StoredPortions(food)
        if isLiquid != before.isLiquid || !hasSamePortion(as: before) {
            let amount = portionAmount.flatMap { $0 > 0 ? $0 : nil }
            portions.set(amount.map { StoredPortion(name: unitName, amount: $0) }, isLiquid: isLiquid, wasLiquid: before.isLiquid)
        }
        return FoodModel(
            ingredientId: food.ingredientId,
            authorId: food.authorId,
            name: trimmed(name),
            brandName: trimmed(brandName).isEmpty ? nil : trimmed(brandName),
            description: food.description,
            measurementMethod: isLiquid ? .volume : .weight,
            nutrients: figures,
            barcode: barcode,
            servingWeight: portions.serving.total,
            portionSize: portions.serving.count,
            portionName: portions.serving.name,
            portionWeight: portions.weight.total,
            weightPortionSize: portions.weight.count,
            weightPortionName: portions.weight.name,
            portionVolume: portions.volume.total,
            volumePortionSize: portions.volume.count,
            volumePortionName: portions.volume.name,
            imageURL: food.imageURL,
            // One drawn in a newer version isn't known here, and isn't lost by changing something else.
            picture: picture == before.picture ? food.picture : picture?.rawValue,
            dateCreated: food.dateCreated,
            dateModified: .now,
            clickCount: food.clickCount,
            bookmarkCount: food.bookmarkCount,
            favouriteCount: food.favouriteCount
        )
    }
}

/// One of a food's portions, as the page shows it: what one is called, and the grams or milliliters in it.
private struct StoredPortion {
    let name: String
    let amount: Double

    init(name: String, amount: Double) {
        self.name = name
        self.amount = amount
    }

    init?(_ food: FoodModel) {
        let portions = StoredPortions(food)
        let stored = food.measurementMethod == .volume ? portions.volume : portions.isServing ? portions.serving : portions.weight
        guard let total = stored.total, total.isFinite, total > 0 else { return nil }
        let name = (stored.name ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
        // "150 ml" for 150 of "ml" is one portion of 150.
        let isNamed = !name.isEmpty && !["g", "ml"].contains(name.lowercased())
        let count = stored.count.flatMap { $0.isFinite && $0 > 0 ? $0 : nil } ?? 1
        self.init(name: isNamed ? name : "", amount: isNamed ? total / count : total)
    }
}

/// The three places a food keeps a portion: "`total` for `count` of `name`".
private struct StoredPortions {
    struct Portion {
        var total: Double?
        var count: Double?
        var name: String?
    }

    var serving: Portion
    var weight: Portion
    var volume: Portion

    init(_ food: FoodModel) {
        serving = Portion(total: food.servingWeight, count: food.portionSize, name: food.portionName)
        weight = Portion(total: food.portionWeight, count: food.weightPortionSize, name: food.weightPortionName)
        volume = Portion(total: food.portionVolume, count: food.volumePortionSize, name: food.volumePortionName)
    }

    /// The serving is read before the other weight.
    var isServing: Bool { serving.total != nil }

    /// Puts a portion where the one it takes the place of was, and a new one where New Food does.
    mutating func set(_ portion: StoredPortion?, isLiquid: Bool, wasLiquid: Bool) {
        let new = Portion(total: portion?.amount, count: portion == nil ? nil : 1, name: portion?.name)
        if isLiquid != wasLiquid {
            (serving, weight, volume) = (Portion(), Portion(), Portion())
        }
        if portion == nil {
            (serving, weight, volume) = (Portion(), Portion(), Portion())
        } else if isLiquid {
            volume = new
        } else if !isServing, weight.total != nil {
            weight = new
        } else {
            serving = new
        }
    }
}
