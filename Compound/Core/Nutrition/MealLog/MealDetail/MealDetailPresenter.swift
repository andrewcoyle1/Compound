//
//  MealDetailPresenter.swift
//  Compound
//
//  Created by Andrew Coyle on 27/10/2025.
//

import SwiftUI

/// A logged meal. Nothing about it changes until Save: what has been changed is kept in `changes`.
@Observable
@MainActor
class MealDetailPresenter {
    let interactor: MealDetailInteractor
    let router: MealDetailRouter
    private let onDeleted: ((MealLogModel) -> Void)?
    private let opened: MealLogModel

    /// What the screen is showing.
    enum Moment: Equatable {
        case meal
        case food(String)
        case part
    }

    enum Sheet: String, Identifiable {
        case more
        case time
        case again
        case note
        case nutrients
        case foodNutrients
        case move
        case recipe
        case figures

        var id: String { rawValue }
    }

    private(set) var moment: Moment = .meal
    var changes = MealChanges()
    /// The amount of the food that is open.
    private(set) var edit: AmountEdit?
    /// What is on the keypad while an amount is typed.
    var typing: KeypadEntry?
    private(set) var part = AtePart()
    var again = LogAgain()
    var sheet: Sheet?
    var isSaving = false
    /// One food on its way to another meal.
    var move: FoodMove?
    /// The recipe this meal is being made into.
    var recipe: RecipeDraft?
    /// The figures of the food that is open, while they are put right.
    var figures: FoodFigures?
    /// The figures' sheet makes room for the camera, and comes back after it.
    var isReadingLabel = false
    /// What the camera in the foot is reading, while it is open.
    var scan: BarcodeScannerDelegate?
    /// Why a label wasn't used.
    var labelNote: String?
    /// The star of the food that is open.
    var isFavourite = false

    init(interactor: MealDetailInteractor, router: MealDetailRouter, delegate: MealDetailDelegate) {
        self.interactor = interactor
        self.router = router
        opened = delegate.meal
        onDeleted = delegate.onDeleted
    }

    func onViewAppear() {
        interactor.trackScreenEvent(event: Event.onAppear(itemCount: opened.items.count))
    }

    func onViewDisappear() {
        interactor.trackEvent(event: Event.onDisappear)
    }

    // MARK: - The meal

    /// The meal as it is logged now, which a save here or on another device moves on from the one it was
    /// opened with.
    var logged: MealLogModel {
        // Its day can have changed since. Silent: a local read, with the meal it was opened with to fall back on.
        interactor.userMeals.first { $0.mealId == opened.mealId } ?? opened
    }

    /// With the changes made that aren't saved.
    var meal: MealLogModel { changes.applied(to: logged) }
    var foods: [MealChanges.Food] { changes.foods(of: logged) }
    var changeCount: Int { changes.count(in: logged) }
    var hasChanges: Bool { changeCount > 0 }

    /// A day's total from Apple Health is counted again each time Health changes, so it can't be edited.
    var isEditable: Bool { !logged.isHealthKitImport }

    /// What the figures are of: the meal, or the part of it that was eaten.
    var shown: MealLogModel {
        guard moment == .part else { return meal }
        var meal = meal
        meal.items = meal.items.map(part.item)
        return meal
    }

    var dayLeft: DayLeft {
        let shown = shown
        // Silent: a local read; empty is the fallback.
        let day = (try? interactor.getMeals(for: shown.dayKey)) ?? []
        return DayLeft(
            moment: Calendar.current.isDateInToday(shown.date) ? .today : .day(shown.date),
            before: DayLeft.Amounts(day.filter { $0.mealId != shown.mealId }),
            adding: DayLeft.Amounts([shown]),
            target: interactor.currentDietPlan?.target(on: shown.date)
        )
    }

    // MARK: - A food's amount

    var openFood: MealChanges.Food? {
        guard case .food(let id) = moment else { return nil }
        return foods.first { $0.id == id }
    }

    func onMealPressed() {
        moment = .meal
        edit = nil
        typing = nil
    }

    func onFoodPressed(_ food: MealChanges.Food) {
        guard isEditable else { return }
        interactor.playHaptic(option: .selection)
        guard !food.isRemoved else {
            changes.putBack(food.id)
            return
        }
        typing = nil
        moment = .food(food.id)
        readFavourite()
        edit = AmountEdit(
            item: food.logged ?? food.item,
            food: interactor.foods.first { food.item.sourceType == .ingredient && $0.ingredientId == food.item.sourceId },
            usual: nil,
            current: food.item
        )
    }

    var usual: UsualAmount? {
        guard let edit else { return nil }
        return Tray.usualAmount(of: edit.key, in: interactor.userMeals, before: .now, except: opened.mealId)
    }

    /// Down at nothing the meal keeps the amount it had, and the button offers to take the food off.
    func onAmountChanged(_ change: (inout AmountEdit) -> Void) {
        guard var edit else { return }
        let choice = edit.choice
        change(&edit)
        if edit.choice != choice { FoodUnits.remember(edit) }
        self.edit = edit
        if edit.value > 0 { keep(edit) }
    }

    private func keep(_ edit: AmountEdit) {
        let item = edit.item
        if item.unit == edit.original.unit, item.amount == edit.original.amount, openFood?.isAdded == false {
            changes.undoChange(of: item.itemId)
        } else {
            changes.change(item)
        }
    }

    var isAtZero: Bool { edit.map { $0.value <= 0 } ?? false }

    /// "was 180 g". `nil` while the amount is the one that is logged.
    var canUndoAmount: Bool {
        guard let openFood, !openFood.isAdded else { return false }
        return openFood.isChanged || isAtZero
    }

    func onUndoAmountPressed() {
        guard let openFood, let logged = openFood.logged else { return }
        changes.undoChange(of: openFood.id)
        onFoodPressed(MealChanges.Food(item: logged, logged: logged, isRemoved: false))
    }

    func onFigurePressed() {
        guard let edit else { return }
        typing = typing == nil ? KeypadEntry(edit.shown, fractionDigits: edit.isInParts ? 2 : 1) : nil
    }

    func onTypedPressed() {
        guard let typing else { return }
        self.typing = nil
        onAmountChanged { $0.show(typing.value) }
    }

    func onTakeOffPressed() {
        guard let openFood else { return }
        interactor.playHaptic(option: .selection)
        // Put back, it is at the amount it had, not at nothing.
        changes.takeOff(openFood.id)
        onMealPressed()
    }

    // MARK: - More food

    /// The logger, to pick from. What is picked waits for Save like any other change.
    func onAddFoodPressed() {
        pick { [weak self] in self?.changes.add($0) }
    }

    func onSwapPressed() {
        guard let openFood else { return }
        pick { [weak self] items in
            guard let self, let first = items.first else { return }
            changes.swap(openFood.id, for: first.atQuantity(of: openFood.item))
            changes.add(Array(items.dropFirst()))
            onMealPressed()
        }
    }

    private func pick(_ onPicked: @escaping ([MealItemModel]) -> Void) {
        let meal = meal
        router.showAddMealView(delegate: AddMealDelegate(
            mealLog: MealLogModel(authorId: meal.authorId, dayKey: meal.dayKey, date: meal.date, items: []),
            onPicked: onPicked
        ))
    }

    // MARK: - Ate part of it

    func onPartPressed() {
        interactor.playHaptic(option: .selection)
        part = AtePart()
        moment = .part
    }

    func onSharePressed(_ share: Double) {
        interactor.playHaptic(option: .selection)
        part.share = share
    }

    func onPartFoodPressed(_ id: String) {
        interactor.playHaptic(option: .selection)
        if part.finished.remove(id) == nil { part.finished.insert(id) }
    }

    func onSavePartPressed() {
        let changed = meal.items.filter { part.item($0) != $0 }
        for item in changed { changes.change(part.item(item)) }
        onSavePressed()
    }

    // MARK: - Saving

    func onSavePressed() {
        save(thenLeave: false)
    }

    /// A meal with nothing left in it is not a thing to keep, so saving that deletes it, asking first.
    private func save(thenLeave leaves: Bool) {
        let meal = meal
        guard !meal.items.isEmpty else {
            onDeletePressed()
            return
        }
        guard !isSaving else { return }
        isSaving = true
        Task {
            defer { isSaving = false }
            interactor.trackEvent(event: Event.saveMealStart)
            do {
                // Before it is saved: from then on its foods have been logged.
                let newFoods = meal.items.newFoods(library: interactor.foods, loggedIn: interactor.userMeals)
                try await interactor.addMeal(meal)
                Task { [interactor] in
                    for food in newFoods { await interactor.saveExternalFood(food) }
                }
                changes = MealChanges()
                onMealPressed()
                interactor.playHaptic(option: .success)
                interactor.trackEvent(event: Event.saveMealSuccess)
                if leaves { router.dismissScreen() }
            } catch {
                interactor.playHaptic(option: .error)
                router.showFailure(String(localized: "Unable to Save Meal"), error: error)
                interactor.trackEvent(event: Event.saveMealFail(error: error))
            }
        }
    }

    func onBackPressed() {
        guard hasChanges else {
            router.dismissScreen()
            return
        }
        router.showUnsavedChanges(
            count: changeCount,
            onSave: { [weak self] in
                Task { @MainActor in self?.save(thenLeave: true) }
            },
            onDiscard: { [weak self] in
                Task { @MainActor in self?.router.dismissScreen() }
            }
        )
    }

    // MARK: - Its time and note

    func onTimeChanged(_ date: Date) {
        changes.date = date
    }

    func onNoteChanged(_ note: String) {
        changes.notes = note
    }

    // MARK: - Again

    var againTimes: [LogAgain.Time] { LogAgain.times(now: .now) }
    var mealAgain: MealLogModel { again.meal(from: meal, authorId: logged.authorId, now: .now) }

    func onLogAgainPressed() {
        again = LogAgain()
        sheet = .again
    }

    func onLogAgainConfirmed() {
        guard !isSaving else { return }
        isSaving = true
        let copy = mealAgain
        sheet = nil
        Task {
            defer { isSaving = false }
            interactor.trackEvent(event: Event.logAgainStart)
            do {
                try await interactor.addMeal(copy)
                interactor.playHaptic(option: .success)
                interactor.trackEvent(event: Event.logAgainSuccess)
                let when = copy.date.formatted(.dateTime.weekday(.wide).hour().minute())
                interactor.showAppToast(AppToast(style: .success, message: String(localized: "Logged for \(when).")))
            } catch {
                interactor.playHaptic(option: .error)
                router.showFailure(String(localized: "Unable to Log Meal"), error: error)
                interactor.trackEvent(event: Event.logAgainFail(error: error))
            }
        }
    }

    /// The same foods in the logger, to change before they are logged.
    func onChangeAgainPressed() {
        let copy = mealAgain
        sheet = nil
        router.showAddMealView(delegate: AddMealDelegate(mealLog: copy))
    }

    // MARK: - Deleting it

    func onDeletePressed() {
        sheet = nil
        let meal = logged
        // Where it can be put back afterwards, there is nothing to ask.
        guard onDeleted == nil else {
            delete(meal)
            return
        }
        router.showAlert(
            title: String(localized: "Delete this meal?"),
            subtitle: String(localized: "This cannot be undone."),
            buttons: {
                AnyView(
                    Group {
                        Button("Delete", role: .destructive) { self.delete(meal) }
                        Button("Cancel", role: .cancel) { }
                    }
                )
            }
        )
    }

    func delete(_ meal: MealLogModel) {
        interactor.trackEvent(event: Event.onDeleteStart)
        Task {
            do {
                try await interactor.deleteMealAndSync(id: meal.mealId, dayKey: meal.dayKey, authorId: meal.authorId)
                interactor.trackEvent(event: Event.onDeleteSuccess)
                onDeleted?(meal)
                router.dismissScreen()
            } catch {
                interactor.trackEvent(event: Event.onDeleteFail(error: error))
                router.showSimpleAlert(title: String(localized: "Unable to delete meal"), subtitle: String(localized: "Please try again."))
            }
        }
    }
}

extension MealDetailPresenter {

    enum Event: LoggableEvent {
        case onAppear(itemCount: Int)
        case onDisappear
        case onDeleteStart
        case onDeleteSuccess
        case onDeleteFail(error: Error)
        case saveMealStart
        case saveMealSuccess
        case saveMealFail(error: Error)
        case logAgainStart
        case logAgainSuccess
        case logAgainFail(error: Error)

        var eventName: String {
            switch self {
            case .onAppear:         return "MealDetailView_Appear"
            case .onDisappear:      return "MealDetailView_Disappear"
            case .onDeleteStart:    return "MealDetailView_Delete_Start"
            case .onDeleteSuccess:  return "MealDetailView_Delete_Success"
            case .onDeleteFail:     return "MealDetailView_Delete_Fail"
            case .saveMealStart:    return "MealDetailView_SaveMeal_Start"
            case .saveMealSuccess:  return "MealDetailView_SaveMeal_Success"
            case .saveMealFail:     return "MealDetailView_SaveMeal_Fail"
            case .logAgainStart:    return "MealDetailView_LogAgain_Start"
            case .logAgainSuccess:  return "MealDetailView_LogAgain_Success"
            case .logAgainFail:     return "MealDetailView_LogAgain_Fail"
            }
        }

        var parameters: [String: Any]? {
            switch self {
            case .onAppear(itemCount: let count):
                return ["item_count": count]
            case .onDeleteFail(error: let error), .saveMealFail(error: let error), .logAgainFail(error: let error):
                return error.eventParameters
            default:
                return nil
            }
        }

        var type: LogType {
            switch self {
            case .onDeleteFail, .saveMealFail, .logAgainFail:
                return .severe
            default:
                return .analytic
            }
        }
    }

}
