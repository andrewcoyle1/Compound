//
//  MealDetailPresenter.swift
//  Compound
//
//  Created by Andrew Coyle on 27/10/2025.
//

import SwiftUI

@Observable
@MainActor
class MealDetailPresenter {
    private let interactor: MealDetailInteractor
    private let router: MealDetailRouter

    init(
        interactor: MealDetailInteractor,
        router: MealDetailRouter
    ) {
        self.interactor = interactor
        self.router = router
    }

    func onViewAppear(delegate: MealDetailDelegate) {
        interactor.trackScreenEvent(event: Event.onAppear(itemCount: delegate.meal.items.count))
    }

    func onViewDisappear() {
        interactor.trackEvent(event: Event.onDisappear)
    }

    /// The meal as it stands now, which an edit here or on another device moves on from the one it was
    /// opened with.
    func meal(_ delegate: MealDetailDelegate) -> MealLogModel {
        // Silent: computed local read; the meal it was opened with is the fallback.
        let meals = (try? interactor.getMeals(for: delegate.meal.dayKey)) ?? []
        return meals.first { $0.mealId == delegate.meal.mealId } ?? delegate.meal
    }

    // MARK: - Its foods

    /// Opens the amount screen for a food and writes the corrected one back into the meal.
    func onEditItemPressed(_ item: MealItemModel, delegate: MealDetailDelegate) {
        router.showMealItemAmountViewView(
            delegate: MealItemAmountViewDelegate(
                item: item,
                onConfirm: { [weak self] updated in
                    self?.save(updated, delegate: delegate)
                }
            )
        )
    }

    private func save(_ item: MealItemModel, delegate: MealDetailDelegate) {
        var updated = meal(delegate)
        guard let index = updated.items.firstIndex(where: { $0.itemId == item.itemId }) else { return }
        updated.items[index] = item
        save(updated, failureTitle: String(localized: "Unable to Update Food"))
    }

    /// Takes a food out. A meal with none left is not a thing to keep, so the last one takes it along,
    /// asking first.
    func onDeleteItemPressed(_ item: MealItemModel, delegate: MealDetailDelegate) {
        var updated = meal(delegate)
        updated.items.removeAll { $0.itemId == item.itemId }
        guard !updated.items.isEmpty else {
            onDeletePressed(meal: updated)
            return
        }
        save(updated, failureTitle: String(localized: "Unable to Remove Food"))
    }

    private func save(_ meal: MealLogModel, failureTitle: String) {
        Task {
            interactor.trackEvent(event: Event.saveMealStart)
            do {
                try await interactor.addMeal(meal)
                interactor.trackEvent(event: Event.saveMealSuccess)
            } catch {
                interactor.playHaptic(option: .error)
                router.showFailure(failureTitle, error: error)
                interactor.trackEvent(event: Event.saveMealFail(error: error))
            }
        }
    }

    // MARK: - The meal

    /// Item nutrients are stored at the amount logged, so a meal's totals are a plain sum — no
    /// scaling, and no need to resolve the underlying foods.
    func macroSummary(for meal: MealLogModel) -> [MacroSummaryItem] {
        let calories = Int(meal.totalCalories.rounded())
        let protein = Int(meal.totalProteinGrams.rounded())
        let carbs = Int(meal.totalCarbGrams.rounded())
        let fat = Int(meal.totalFatGrams.rounded())

        return [
            MacroSummaryItem(label: String(localized: "Calories"), value: String(calories)),
            MacroSummaryItem(label: String(localized: "Protein"), value: "\(protein)g"),
            MacroSummaryItem(label: String(localized: "Carbs"), value: "\(carbs)g"),
            MacroSummaryItem(label: String(localized: "Fat"), value: "\(fat)g")
        ]
    }

    struct MacroSummaryItem: Identifiable {
        var id: String { label }
        let label: String
        let value: String
    }

    func onDeletePressed(meal: MealLogModel) {
        // Deleting a logged meal cannot be undone, so it is confirmed first.
        router.showAlert(
            title: String(localized: "Delete this meal?"),
            subtitle: String(localized: "This cannot be undone."),
            buttons: {
                AnyView(
                    Group {
                        Button("Delete", role: .destructive) {
                            self.delete(meal: meal)
                        }
                        Button("Cancel", role: .cancel) { }
                    }
                )
            }
        )
    }

    private func delete(meal: MealLogModel) {
        interactor.trackEvent(event: Event.onDeleteStart)
        Task {
            do {
                try await interactor.deleteMealAndSync(
                    id: meal.mealId,
                    dayKey: meal.dayKey,
                    authorId: meal.authorId
                )
                interactor.trackEvent(event: Event.onDeleteSuccess)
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
            }
        }

        var parameters: [String: Any]? {
            switch self {
            case .onAppear(itemCount: let count):
                return ["item_count": count]
            case .onDeleteFail(error: let error), .saveMealFail(error: let error):
                return error.eventParameters
            default:
                return nil
            }
        }

        var type: LogType {
            switch self {
            case .onDeleteFail, .saveMealFail:
                return .severe
            default:
                return .analytic
            }
        }
    }

}
