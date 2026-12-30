import SwiftUI

@Observable
@MainActor
class FoodItemQuickAddPresenter {
    
    private let interactor: FoodItemQuickAddInteractor
    private let router: FoodItemQuickAddRouter
    
    var quickAddName: String = ""
    var energyValue: Double?
    var unitOfEnergy: EnergyUnit = .kcal
    
    var proteinValue: Double?
    var carbsValue: Double?
    var fatsValue: Double?
    var alcoholValue: Double?
    
    /// What the keypad is setting.
    enum Field: Hashable, CaseIterable {
        case energy, protein, carbs, fat, alcohol
    }

    private(set) var field: Field = .energy
    var typing: KeypadEntry?

    /// Atwater factors.
    var computedTotalEnergy: Int {
        let protein = (proteinValue ?? 0) * 4
        let carbs = (carbsValue ?? 0) * 4
        let fats = (fatsValue ?? 0) * 9
        let alcohol = (alcoholValue ?? 0) * 7
        return Int((protein + carbs + fats + alcohol).rounded())
    }
    
    init(interactor: FoodItemQuickAddInteractor, router: FoodItemQuickAddRouter) {
        self.interactor = interactor
        self.router = router
    }
    
    /// The macro sum in the unit the energy field is showing, for the footer under it. It printed
    /// the kcal figure beside whichever unit was picked, so in kilojoules it was 4.2 times low.
    var macroEnergyInSelectedUnit: Int {
        unitOfEnergy == .kjoule
            ? Int((Double(computedTotalEnergy) * Self.kilojoulesPerKilocalorie).rounded())
            : computedTotalEnergy
    }

    /// Energy in kcal, which is what `NutrientKey.calories` stores. A typed-in figure wins over the
    /// macro sum, so a user who knows the label value is not overruled by rounding in the macros.
    var resolvedCalories: Double {
        guard let energyValue, energyValue > 0 else { return Double(computedTotalEnergy) }
        return unitOfEnergy == .kjoule ? energyValue / Self.kilojoulesPerKilocalorie : energyValue
    }

    /// Nothing is worth logging without some energy behind it. A name can wait.
    var canSubmit: Bool { resolvedCalories > 0 }

    // MARK: - Setting it

    func amount(of field: Field) -> Double? {
        switch field {
        case .energy: energyValue
        case .protein: proteinValue
        case .carbs: carbsValue
        case .fat: fatsValue
        case .alcohol: alcoholValue
        }
    }

    /// The energy in the unit picked, from the macros until one is set.
    var energyShown: Double {
        unitOfEnergy == .kjoule ? resolvedCalories * Self.kilojoulesPerKilocalorie : resolvedCalories
    }

    /// The marks are Compound's own choice: fifty kilocalories is as near as a guess gets.
    var scale: RulerScale {
        let isKilojoules = unitOfEnergy == .kjoule
        let reach = isKilojoules ? 12_000.0 : 3_000
        return RulerScale(range: 0...max(reach, (energyShown / 1_000).rounded(.up) * 1_000), step: isKilojoules ? 200 : 50, marksPerNumber: 5)
    }

    /// The macros say something else than the energy that was set.
    var macrosDisagree: Bool {
        guard let energyValue, energyValue > 0, computedTotalEnergy > 0 else { return false }
        return abs(Double(computedTotalEnergy) - resolvedCalories) >= 1
    }

    func onEnergyChanged(_ value: Double) {
        energyValue = value
    }

    func onUseMacrosPressed() {
        interactor.playHaptic(option: .selection)
        energyValue = nil
    }

    func onEnergyUnitPressed(_ unit: EnergyUnit) {
        guard unit != unitOfEnergy else { return }
        interactor.playHaptic(option: .selection)
        let calories = resolvedCalories
        let isSet = (energyValue ?? 0) > 0
        unitOfEnergy = unit
        if isSet { energyValue = (unit == .kjoule ? calories * Self.kilojoulesPerKilocalorie : calories).rounded() }
        typing = nil
    }

    func onFieldPressed(_ field: Field) {
        guard typing == nil || field != self.field else {
            typing = nil
            return
        }
        self.field = field
        let value = field == .energy ? energyShown : amount(of: field) ?? 0
        typing = KeypadEntry(value, fractionDigits: field == .energy ? 0 : 1, wholeDigits: field == .energy ? 5 : 4)
    }

    /// Nothing is no figure, not a zero.
    func onTypedPressed() {
        guard let typing else { return }
        self.typing = nil
        let value = typing.value > 0 ? typing.value : nil
        switch field {
        case .energy: energyValue = value
        case .protein: proteinValue = value
        case .carbs: carbsValue = value
        case .fat: fatsValue = value
        case .alcohol: alcoholValue = value
        }
    }

    // MARK: - Its day

    func dayLeft(delegate: FoodItemQuickAddDelegate) -> DayLeft {
        let date = delegate.plateDate ?? .now
        // Silent: a local read; empty is the fallback.
        let meals = (try? interactor.getMeals(for: date.dayKey)) ?? []
        return .after(quickAddItem(), plate: delegate.plate, on: date, meals: meals, plan: interactor.currentDietPlan)
    }

    // MARK: - Logging it

    private static let kilojoulesPerKilocalorie: Double = 4.184

    /// Adds the typed macros to the plate being built, leaving the user in the picker's parent to
    /// keep adding. This is the same hand-back every other picker mode performs.
    func onQuickAddPressed(delegate: FoodItemQuickAddDelegate) {
        guard canSubmit else { return }
        interactor.trackEvent(event: Event.onQuickAdd(name: trimmedName))
        interactor.playHaptic(option: .success)
        delegate.onPick(quickAddItem())
        router.dismissScreen()
    }

    /// Set once Log has put the item on the plate, so a second Log after a failed save does not
    /// add it twice.
    private var hasAddedForLog = false

    /// Adds the typed macros and logs the plate; logging closes the logger with the picker in it.
    func onLogPressed(delegate: FoodItemQuickAddDelegate, onLog: () -> Void) {
        guard canSubmit else { return }
        if !hasAddedForLog {
            hasAddedForLog = true
            interactor.trackEvent(event: Event.onQuickAdd(name: trimmedName))
            delegate.onPick(quickAddItem())
        }
        onLog()
    }

    private var trimmedName: String {
        let name = quickAddName.trimmingCharacters(in: .whitespacesAndNewlines)
        return name.isEmpty ? String(localized: "Quick Add") : name
    }

    /// Unlike every other mode there is no food behind this item, so the values are absolute
    /// rather than per 100g and go through unscaled.
    private func quickAddItem() -> MealItemModel {
        MealItemModel(
            itemId: UUID().uuidString,
            sourceType: .quickAdd,
            sourceId: UUID().uuidString,
            displayName: trimmedName,
            amount: 1,
            unit: "serving",
            resolvedGrams: nil,
            resolvedMilliliters: nil,
            nutrients: quickAddNutrients
        )
    }

    /// Alcohol has no `NutrientKey`, so it is folded into the calorie figure by
    /// `computedTotalEnergy` rather than stored in its own right.
    private var quickAddNutrients: NutrientMap {
        var nutrients = NutrientMap([.calories: resolvedCalories])
        if let proteinValue, proteinValue > 0 { nutrients[.protein] = proteinValue }
        if let carbsValue, carbsValue > 0 { nutrients[.carbs] = carbsValue }
        if let fatsValue, fatsValue > 0 { nutrients[.fatTotal] = fatsValue }
        return nutrients
    }
}

extension FoodItemQuickAddPresenter {
    
    enum Event: LoggableEvent {
        case onQuickAdd(name: String)

        var eventName: String {
            switch self {
            case .onQuickAdd:               return "FoodItemQuickAddView_QuickAdd"
            }
        }

        var parameters: [String: Any]? {
            switch self {
            case .onQuickAdd(name: let name):
                return ["food_name": name]
            }
        }

        var type: LogType {
            .analytic
        }
    }

}
