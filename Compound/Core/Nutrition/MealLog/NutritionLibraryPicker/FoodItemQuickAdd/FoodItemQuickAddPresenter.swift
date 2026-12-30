import SwiftUI

@Observable
@MainActor
class FoodItemQuickAddPresenter {
    
    private let interactor: FoodItemQuickAddInteractor
    private let router: FoodItemQuickAddRouter
    
    var quickAddName: String = ""
    var energyValue: Double?
    var unitOfEnergy: EnergyUnit
    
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
    
    /// Everything eaten that day, in one figure.
    private(set) var isWholeDay = false
    private(set) var drink: QuickDrink?
    private(set) var glasses = 0

    private let defaults: UserDefaults
    static let energyUnitKey = "quick_add_energy_unit"

    init(interactor: FoodItemQuickAddInteractor, router: FoodItemQuickAddRouter, defaults: UserDefaults = .standard) {
        self.interactor = interactor
        self.router = router
        self.defaults = defaults
        // The unit the last label was in.
        unitOfEnergy = defaults.string(forKey: Self.energyUnitKey).flatMap(EnergyUnit.init) ?? .kcal
    }

    func onViewAppear(delegate: FoodItemQuickAddDelegate) {
        history = QuickAddHistory(meals: interactor.userMeals, at: delegate.plateDate ?? .now)
    }

    // MARK: - What it can start from

    private(set) var history = QuickAddHistory(meals: [], at: .now)

    var sizes: [QuickAddHistory.Size] { isWholeDay ? [] : history.sizes }
    var repeats: [QuickAddHistory.Repeat] { isWholeDay ? [] : history.repeats }

    func onSizePressed(_ size: QuickAddHistory.Size) {
        interactor.playHaptic(option: .selection)
        set(calories: size.calories)
    }

    func isPicked(_ size: QuickAddHistory.Size) -> Bool {
        (energyValue ?? 0) > 0 && abs(resolvedCalories - size.calories) < 0.5
    }

    func onRepeatPressed(_ meal: QuickAddHistory.Repeat) {
        interactor.playHaptic(option: .selection)
        let nutrients = meal.item.nutrients
        quickAddName = meal.item.displayName
        set(calories: meal.calories)
        proteinValue = nutrients[.protein]
        carbsValue = nutrients[.carbs]
        fatsValue = nutrients[.fatTotal]
        alcoholValue = nutrients[.alcohol]
    }

    /// Once more is another glass.
    func onDrinkPressed(_ pressed: QuickDrink) {
        interactor.playHaptic(option: .selection)
        glasses = pressed == drink ? glasses + 1 : 1
        drink = pressed
        set(calories: pressed.calories * Double(glasses))
        alcoholValue = QuickDrink.alcoholGrams * Double(glasses)
    }

    private func set(calories: Double) {
        typing = nil
        energyValue = unitOfEnergy == .kjoule ? (calories * Self.kilojoulesPerKilocalorie).rounded() : calories
    }

    // MARK: - A whole day

    /// A day gone by with nothing logged can be put down as one figure.
    func canBeWholeDay(delegate: FoodItemQuickAddDelegate) -> Bool {
        guard let date = delegate.plateDate, !Calendar.current.isDateInToday(date), date < .now, delegate.plate.isEmpty else { return false }
        // Silent: a local read; empty is the fallback.
        return ((try? interactor.getMeals(for: date.dayKey)) ?? []).isEmpty
    }

    func onWholeDayChanged(_ isOn: Bool) {
        interactor.playHaptic(option: .selection)
        isWholeDay = isOn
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
        // A drink has more in it than its alcohol, and nobody was asked for the rest.
        guard drink == nil else { return false }
        return abs(Double(computedTotalEnergy) - resolvedCalories) >= max(1, resolvedCalories * 0.05)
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
        defaults.set(unit.rawValue, forKey: Self.energyUnitKey)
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
        return .after(quickAddItem(delegate: delegate), plate: delegate.plate, on: date, meals: meals, plan: interactor.currentDietPlan)
    }

    // MARK: - Logging it

    private static let kilojoulesPerKilocalorie: Double = 4.184

    /// Adds the typed macros to the plate being built, leaving the user in the picker's parent to
    /// keep adding. This is the same hand-back every other picker mode performs.
    func onQuickAddPressed(delegate: FoodItemQuickAddDelegate) {
        guard canSubmit else { return }
        checked(delegate: delegate) { [weak self] in self?.add(delegate: delegate) }
    }

    private func add(delegate: FoodItemQuickAddDelegate) {
        interactor.trackEvent(event: Event.onQuickAdd(name: trimmedName(delegate: delegate)))
        interactor.playHaptic(option: .success)
        delegate.onPick(quickAddItem(delegate: delegate))
        router.dismissScreen()
    }

    /// Set once Log has put the item on the plate, so a second Log after a failed save does not
    /// add it twice.
    private var hasAddedForLog = false

    /// Adds the typed macros and logs the plate; logging closes the logger with the picker in it.
    func onLogPressed(delegate: FoodItemQuickAddDelegate, onLog: @escaping () -> Void) {
        guard canSubmit else { return }
        checked(delegate: delegate) { [weak self] in self?.log(delegate: delegate, onLog: onLog) }
    }

    private func log(delegate: FoodItemQuickAddDelegate, onLog: () -> Void) {
        if !hasAddedForLog {
            hasAddedForLog = true
            interactor.trackEvent(event: Event.onQuickAdd(name: trimmedName(delegate: delegate)))
            delegate.onPick(quickAddItem(delegate: delegate))
        }
        onLog()
    }

    // MARK: - A zero too many

    /// What `6,500` was most likely meant to be.
    var withoutAZero: Double { (resolvedCalories / 10).rounded() }

    private func looksMistyped(delegate: FoodItemQuickAddDelegate) -> Bool {
        // A whole day can well be more than any one meal.
        isWholeDay ? resolvedCalories > 10_000 : history.looksMistyped(resolvedCalories)
    }

    private func checked(delegate: FoodItemQuickAddDelegate, then submit: @escaping @MainActor @Sendable () -> Void) {
        guard looksMistyped(delegate: delegate) else { return submit() }
        let typed = Format.kcal(resolvedCalories)
        let meant = withoutAZero
        router.showConfirmationDialog(
            title: String(localized: "\(typed) for \(mealName(delegate: delegate))?"),
            subtitle: history.biggest.map { String(localized: "Your biggest was \(Format.kcal($0)).") },
            buttons: {
                AnyView(Group {
                    Button("It Was \(Format.kcal(meant))") {
                        self.set(calories: meant)
                        submit()
                    }
                    Button("Log \(typed)", action: submit)
                    Button("Cancel", role: .cancel) { }
                })
            }
        )
    }

    // MARK: - Its name

    /// What it is logged as when nobody names it.
    func mealName(delegate: FoodItemQuickAddDelegate) -> String {
        if isWholeDay { return String(localized: "Whole Day") }
        return drink?.title ?? MealName(at: delegate.plateDate ?? .now).title
    }

    private func trimmedName(delegate: FoodItemQuickAddDelegate) -> String {
        let name = quickAddName.trimmingCharacters(in: .whitespacesAndNewlines)
        return name.isEmpty ? mealName(delegate: delegate) : name
    }

    /// Unlike every other mode there is no food behind this item, so the values are absolute
    /// rather than per 100g and go through unscaled.
    private func quickAddItem(delegate: FoodItemQuickAddDelegate) -> MealItemModel {
        MealItemModel(
            itemId: UUID().uuidString,
            sourceType: .quickAdd,
            sourceId: UUID().uuidString,
            displayName: trimmedName(delegate: delegate),
            amount: 1,
            unit: "serving",
            resolvedGrams: nil,
            resolvedMilliliters: nil,
            nutrients: quickAddNutrients
        )
    }

    /// Only what was given: energy the macros don't explain stays unexplained.
    private var quickAddNutrients: NutrientMap {
        var nutrients = NutrientMap([.calories: resolvedCalories])
        if let proteinValue, proteinValue > 0 { nutrients[.protein] = proteinValue }
        if let carbsValue, carbsValue > 0 { nutrients[.carbs] = carbsValue }
        if let fatsValue, fatsValue > 0 { nutrients[.fatTotal] = fatsValue }
        if let alcoholValue, alcoholValue > 0 { nutrients[.alcohol] = alcoholValue }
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
