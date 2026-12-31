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
            (unit == .kjoule ? value * Self.kilojoulesPerKilocalorie : value / Self.kilojoulesPerKilocalorie).rounded()
        }
        energyUnit = unit
    }

    /// The figures beyond the four on the screen that have been filled in.
    var extraCount: Int {
        nutrients.count { !Self.mainKeys.contains($0.key) }
    }

    static let mainKeys: Set<NutrientKey> = [.calories, .protein, .carbs, .fatTotal]

    /// Energy is the one figure every food has, and a portion's figures mean nothing without its size.
    var isComplete: Bool {
        !trimmed(name).isEmpty && (energy ?? 0) > 0 && (basis != .portion || (portionAmount ?? 0) > 0)
    }

    var isEmpty: Bool {
        trimmed(name).isEmpty && trimmed(brandName).isEmpty && barcode == nil && picture == nil && energy == nil
            && !nutrients.contains { _ in true } && portionAmount == nil && trimmed(portionName).isEmpty
    }

    /// `nil` until it is complete.
    func food(authorId: String) -> FoodModel? {
        guard isComplete else { return nil }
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
