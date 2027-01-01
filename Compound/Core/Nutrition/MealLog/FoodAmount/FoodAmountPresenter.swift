//
//  FoodAmountPresenter.swift
//  Compound
//

import SwiftUI

/// How much of a food or a recipe, before it is logged: on the plate being filled, or by itself.
@Observable
@MainActor
class FoodAmountPresenter {
    private let interactor: FoodAmountInteractor
    private let router: FoodAmountRouter
    private let delegate: FoodAmountDelegate

    enum Sheet: String, Identifiable {
        case time
        case nutrients

        var id: String { rawValue }
    }

    /// What the keypad is setting.
    enum Typing {
        case amount
        case pot
    }

    private(set) var pick: RecentPick
    private(set) var edit: AmountEdit
    /// How a recipe is counted.
    private(set) var counting: RecipeCounting = .servings
    /// The cooked pot's weight in grams, once it is known.
    private(set) var pot: Double?
    var typing: KeypadEntry?
    private(set) var typingWhat: Typing = .amount
    /// The time it was eaten. `nil` is now.
    private(set) var eatenAt: Date?
    var sheet: Sheet?
    private(set) var isFavourite = false
    private(set) var isSaving = false
    private(set) var isDeleting = false
    private var usualItem: UsualAmount?

    init(interactor: FoodAmountInteractor, router: FoodAmountRouter, delegate: FoodAmountDelegate) {
        self.interactor = interactor
        self.router = router
        self.delegate = delegate
        pick = delegate.pick
        // What is on the plate already, or as it was last logged: the amount and the unit.
        let item = delegate.plate.first { $0.foodKey == delegate.pick.foodKey } ?? delegate.pick.item(lastLoggedIn: interactor.userMeals)
        if case .food(let food) = delegate.pick {
            edit = AmountEdit(item: item, food: food, usual: nil)
        } else {
            edit = AmountEdit(item: item, food: nil, usual: nil)
        }
        if case .recipe(let recipe) = delegate.pick, let weight = recipe.totalWeight, weight.isFinite, weight > 0 {
            pot = weight
        }
        usualItem = Tray.usualAmount(of: delegate.pick.foodKey, in: interactor.userMeals, before: .now)
    }

    func onViewAppear() {
        readFavourite()
        interactor.trackScreenEvent(event: Event.onAppear)
    }

    func onViewDisappear() {
        interactor.trackEvent(event: Event.onDisappear)
    }

    // MARK: - What it is

    var food: FoodModel? {
        guard case .food(let food) = pick else { return nil }
        return food
    }

    var recipe: RecipeTemplateModel? {
        guard case .recipe(let recipe) = pick else { return nil }
        return recipe
    }

    var name: String { food?.name ?? recipe?.name ?? "" }

    var detail: String? {
        if let recipe {
            let servings = AmountFigure.text(NutritionScaling.servingDivisor(recipe), isInParts: true)
            return String(localized: "Your recipe, makes \(servings)")
        }
        let parts = [food?.brandName, food?.description].compactMap(\.self).filter { !$0.isEmpty }
        return parts.isEmpty ? nil : parts.joined(separator: ", ")
    }

    /// As it would be logged. A recipe is always logged in servings, however it was counted.
    var item: MealItemModel {
        switch pick {
        case .food(let food): food.mealItem(amount: edit.value, unit: edit.unit)
        case .recipe(let recipe): recipe.mealItem(servings: servings(of: recipe))
        }
    }

    private func servings(of recipe: RecipeTemplateModel) -> Double {
        guard counting == .plateWeight else { return edit.value }
        return PotWeight(recipe: recipe, grams: pot ?? 0).servings(onPlate: edit.value)
    }

    // MARK: - The amount

    /// The amount most often logged, as this is counted now.
    var usual: UsualAmount? {
        guard let usualItem, let recipe, counting == .plateWeight else { return self.usualItem }
        guard let pot else { return nil }
        let weight = PotWeight(recipe: recipe, grams: pot)
        return UsualAmount(item: weight.item(plate: weight.plate(of: usualItem.item.amount)), times: usualItem.times)
    }

    /// The amount that meets the day's protein.
    var protein: Double? { dayLeft.amountMeetingProtein(amount: edit.shown) }

    func onAmountChanged(_ change: (inout AmountEdit) -> Void) {
        change(&edit)
        if counting == .all { counting = .servings }
    }

    func onFigurePressed() {
        typingWhat = .amount
        typing = typing == nil ? KeypadEntry(edit.shown, fractionDigits: edit.isInParts ? 2 : 1) : nil
    }

    func onPotPressed() {
        let isTyping = typing != nil && typingWhat == .pot
        typingWhat = .pot
        typing = isTyping ? nil : KeypadEntry(pot ?? 0, fractionDigits: 0, wholeDigits: 5)
    }

    func onTypedPressed() {
        guard let typing else { return }
        self.typing = nil
        switch typingWhat {
        case .amount: onAmountChanged { $0.show(typing.value) }
        case .pot: setPot(typing.value)
        }
    }

    // MARK: - A recipe's amount

    func onCountingPressed(_ choice: RecipeCounting) {
        typing = nil
        guard let recipe, choice != counting else { return }
        interactor.playHaptic(option: .selection)
        let servings = servings(of: recipe)
        switch choice {
        case .servings:
            edit = Self.edit(of: recipe, servings: servings)
        case .all:
            edit = Self.edit(of: recipe, servings: NutritionScaling.servingDivisor(recipe))
        case .plateWeight:
            // Without the pot's weight a plate's says nothing, so that comes first.
            guard let pot else { return onPotPressed() }
            let weight = PotWeight(recipe: recipe, grams: pot)
            edit = AmountEdit(item: weight.item(plate: weight.plate(of: servings)), food: nil, usual: nil)
        }
        counting = choice
    }

    private static func edit(of recipe: RecipeTemplateModel, servings: Double) -> AmountEdit {
        AmountEdit(item: recipe.mealItem(servings: servings), food: nil, usual: nil)
    }

    /// The plate keeps its own weight when the pot's is corrected.
    private func setPot(_ grams: Double) {
        guard let recipe, grams > 0 else { return }
        pot = grams
        if counting == .plateWeight {
            edit = AmountEdit(item: PotWeight(recipe: recipe, grams: grams).item(plate: edit.value), food: nil, usual: nil)
        } else {
            onCountingPressed(.plateWeight)
        }
    }

    // MARK: - Raw or cooked

    /// Whether it was weighed raw or cooked, when the library has both.
    var cookedState: CookedPair.State? {
        guard let food, CookedPair.counterpart(of: food, in: interactor.foods) != nil else { return nil }
        return CookedPair.state(of: food)
    }

    /// The other food at the same weight: the scale read the same, whichever it was.
    func onCookedStatePressed(_ state: CookedPair.State) {
        guard let food, state != cookedState, let other = CookedPair.counterpart(of: food, in: interactor.foods) else { return }
        interactor.playHaptic(option: .selection)
        let quantity = NutritionScaling.baseAmount(edit.value, in: edit.unit)
        pick = .food(other)
        edit = AmountEdit(item: other.mealItem(amount: NutritionScaling.rounded(quantity)), food: other, usual: nil)
        usualItem = Tray.usualAmount(of: pick.foodKey, in: interactor.userMeals, before: .now)
        typing = nil
        readFavourite()
    }

    // MARK: - Its day

    /// Whether it goes on a plate being filled, not straight into the day.
    var isForPlate: Bool { delegate.onPick != nil }
    var canLogPlate: Bool { delegate.onLog != nil }

    private var date: Date { delegate.plateDate ?? eatenAt ?? .now }

    var dayLeft: DayLeft {
        // Silent: a local read; empty is the fallback.
        let meals = (try? interactor.getMeals(for: date.dayKey)) ?? []
        return .after(item, plate: delegate.plate, on: date, meals: meals, plan: interactor.currentDietPlan)
    }

    var place: MealPlace { MealPlace(at: date, in: interactor.userMeals) }

    /// "now, 6:40 PM", or the meal it joins.
    var placeDetail: String {
        let place = place
        if let meal = place.joining {
            return String(localized: "with \(meal.items.count) foods, \(meal.date.formatted(date: .omitted, time: .shortened))")
        }
        guard eatenAt != nil else {
            return String(localized: "now, \(place.date.formatted(date: .omitted, time: .shortened))")
        }
        return place.date.formatted(.dateTime.weekday(.abbreviated).hour().minute())
    }

    func onTimeChanged(_ date: Date) {
        eatenAt = date
    }

    // MARK: - Logging it

    var canLog: Bool {
        let amount = item.amount
        return amount.isFinite && amount > 0 && !isSaving
    }

    /// What this put on the plate, so a second Log after a failed save doesn't add it twice.
    private var added: MealItemModel?

    /// Back to the list it was picked from, so a second tap on the row can't add another.
    func onAddPressed() {
        guard canLog, let onPick = delegate.onPick else { return }
        FoodUnits.remember(edit)
        interactor.playHaptic(option: .success)
        onPick(item)
        router.dismissScreen()
    }

    func onLogPressed() {
        guard canLog else { return }
        FoodUnits.remember(edit)
        guard let onPick = delegate.onPick else { return save() }
        let item = item
        if added?.foodKey != item.foodKey || added?.amount != item.amount || added?.unit != item.unit {
            added = item
            onPick(item)
        }
        // This closes the whole logger, this screen with it. Leaving here as well would be a second
        // transition at once, and the system drops one of them.
        delegate.onLog?()
    }

    private func save() {
        guard let userId = interactor.currentUser?.userId else { return }
        isSaving = true
        let place = place
        let meal = place.meal(adding: item, authorId: userId)
        interactor.trackEvent(event: Event.logStart)
        Task {
            defer { isSaving = false }
            do {
                try await interactor.addMeal(meal)
                interactor.trackEvent(event: Event.logSuccess)
                interactor.playHaptic(option: .success)
                interactor.showAppToast(AppToast(style: .success, message: String(localized: "Logged in \(place.name.title).")))
                router.dismissScreen()
            } catch {
                interactor.trackEvent(event: Event.logFail(error: error))
                interactor.playHaptic(option: .error)
                router.showFailure(String(localized: "Unable to Log Food"), error: error)
            }
        }
    }

    // MARK: - Favorites

    private func readFavourite() {
        switch pick {
        case .food(let food): isFavourite = interactor.isFavouriteFood(id: food.id)
        case .recipe(let recipe): isFavourite = interactor.isFavouriteRecipe(id: recipe.id)
        }
    }

    func onFavouritePressed() {
        let isOn = !isFavourite
        isFavourite = isOn
        interactor.playHaptic(option: .selection)
        interactor.trackEvent(event: Event.favouriteStart)
        let pick = pick
        Task {
            do {
                switch pick {
                case .food(let food): try await interactor.setFavouriteFood(id: food.id, isFavourite: isOn)
                case .recipe(let recipe): try await interactor.setFavouriteRecipe(id: recipe.id, isFavourite: isOn)
                }
                interactor.trackEvent(event: Event.favouriteSuccess)
            } catch {
                readFavourite()
                interactor.trackEvent(event: Event.favouriteFail(error: error))
                router.showFailure(String(localized: "Unable to Update Favorites"), error: error)
            }
        }
    }

    // MARK: - Changing one of one's own

    var canEdit: Bool {
        guard let userId = interactor.currentUser?.userId else { return false }
        return (food?.authorId ?? recipe?.authorId) == userId
    }

    func onEditPressed() {
        typing = nil
        switch pick {
        case .food(let food):
            router.showCreateFoodView(delegate: CreateFoodDelegate(editing: food, onSaved: { [weak self] in self?.onEdited(.food($0)) }))
        case .recipe(let recipe):
            router.showCreateRecipeView(delegate: CreateRecipeDelegate(editing: recipe, onSaved: { [weak self] in self?.onEdited(.recipe($0)) }))
        }
    }

    /// The same amount of it as it is now, here and on the plate being filled.
    private func onEdited(_ changed: RecentPick) {
        let item = item
        pick = changed
        switch changed {
        case .food(let food):
            edit = AmountEdit(item: food.again(item), food: food, usual: nil)
        case .recipe(let recipe):
            counting = .servings
            edit = Self.edit(of: recipe, servings: item.amount)
            pot = recipe.totalWeight.flatMap { $0.isFinite && $0 > 0 ? $0 : nil }
        }
        if let onPlate = delegate.plate.first(where: { $0.foodKey == changed.foodKey }) { delegate.onPick?(changed.again(onPlate)) }
    }

    // MARK: - Deleting a food of one's own

    var canDelete: Bool {
        guard let food, let userId = interactor.currentUser?.userId else { return false }
        return food.authorId == userId
    }

    func onDeletePressed() {
        guard let food else { return }
        router.showAlert(
            title: String(localized: "Delete Food"),
            subtitle: String(localized: "Are you sure you want to delete '\(food.name)'? This action cannot be undone."),
            buttons: {
                AnyView(HStack {
                    Button("Delete", role: .destructive) {
                        Task { await self.delete(food, onDismiss: { self.router.dismissScreen() }) }
                    }
                    Button("Cancel", role: .cancel) { }
                })
            }
        )
    }

    /// `onDismiss` is the router's in the app; a parameter so a test can see it happen.
    func delete(_ food: FoodModel, onDismiss: @escaping () -> Void) async {
        isDeleting = true
        interactor.trackEvent(event: Event.deleteStart)
        do {
            try await interactor.deleteFood(ingredientId: food.id)
            interactor.trackEvent(event: Event.deleteSuccess)
            onDismiss()
        } catch {
            isDeleting = false
            interactor.trackEvent(event: Event.deleteFail(error: error))
            router.showSimpleAlert(title: String(localized: "Failed to delete food"), subtitle: String(localized: "Please try again later"))
        }
    }
}

extension FoodAmountPresenter {
    enum Event: LoggableEvent {
        case onAppear
        case onDisappear
        case logStart
        case logSuccess
        case logFail(error: Error)
        case favouriteStart
        case favouriteSuccess
        case favouriteFail(error: Error)
        case deleteStart
        case deleteSuccess
        case deleteFail(error: Error)

        var eventName: String {
            "FoodAmountView_" + step
        }

        private var step: String {
            switch self {
            case .onAppear:         "Appear"
            case .onDisappear:      "Disappear"
            case .logStart:         "Log_Start"
            case .logSuccess:       "Log_Success"
            case .logFail:          "Log_Fail"
            case .favouriteStart:   "Favourite_Start"
            case .favouriteSuccess: "Favourite_Success"
            case .favouriteFail:    "Favourite_Fail"
            case .deleteStart:      "Delete_Start"
            case .deleteSuccess:    "Delete_Success"
            case .deleteFail:       "Delete_Fail"
            }
        }

        var parameters: [String: Any]? {
            switch self {
            case .logFail(error: let error), .favouriteFail(error: let error), .deleteFail(error: let error):
                error.eventParameters
            default:
                nil
            }
        }

        var type: LogType {
            switch self {
            case .logFail, .favouriteFail, .deleteFail: .severe
            default: .analytic
            }
        }
    }
}
