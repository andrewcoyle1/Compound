//
//  MealDetailPresenter+Foods.swift
//  Compound
//
//  What can be done with one food of a logged meal, and the meal made into a recipe. Each has its own
//  button, so each is saved at once: the changes waiting for Save stay as they are.
//

import SwiftUI

extension MealDetailPresenter {

    // MARK: - Editing

    /// Nothing is left to open once every food has been taken off.
    var canEdit: Bool { isEditable && foods.contains { !$0.isRemoved } }

    /// The first food opens, with the others, and a way to add one, across the top.
    func onEditPressed() {
        guard let first = foods.first(where: { !$0.isRemoved }) else { return }
        onFoodPressed(first)
    }

    /// Once Save or Done is the main button, adding stays beside it.
    var offersAddFoodBesideMain: Bool {
        isEditable && moment != .part && typing == nil && !isAtZero && (hasChanges || moment != .meal)
    }

    // MARK: - Another meal

    /// The day's other meals, to move a food to.
    var otherMeals: [MealLogModel] { FoodMove.meals(near: logged, in: interactor.userMeals) }

    /// A new meal is one eaten now, so it is offered only today. Another day has its own tile.
    var canMoveToNewMeal: Bool { Calendar.current.isDateInToday(logged.date) }

    /// One that isn't saved yet has nowhere to move from. Nor can the last food take the meal along while
    /// something else about it waits for Save.
    var canMoveFood: Bool {
        guard let openFood, let logged = openFood.logged else { return false }
        let ownChange = openFood.isChanged ? 1 : 0
        return self.logged.items.contains { $0.itemId != logged.itemId } || changeCount == ownChange
    }

    /// The meal it goes to, with it in.
    var moveTarget: MealLogModel? { move?.target(in: interactor.userMeals, now: .now) }

    func onMovePressed() {
        guard let openFood, canMoveFood else { return }
        move = FoodMove(item: openFood.item, source: logged, place: otherMeals.first.map { .meal($0.mealId) })
        sheet = .move
    }

    func onMovePlacePressed(_ place: FoodMove.Place) {
        interactor.playHaptic(option: .selection)
        move?.place = place
    }

    func onMoveConfirmed() {
        guard !isSaving, let move, let target = moveTarget else { return }
        isSaving = true
        sheet = nil
        Task {
            defer { isSaving = false }
            interactor.trackEvent(event: FoodEvent.moveStart)
            do {
                // Into the one before out of the other: a failure between them leaves it twice, never lost.
                try await interactor.addMeal(target)
                let left = move.left
                if left.items.isEmpty {
                    try await interactor.deleteMealAndSync(id: left.mealId, dayKey: left.dayKey, authorId: left.authorId)
                } else {
                    try await interactor.addMeal(left)
                }
                changes.forget(move.item.itemId)
                onMealPressed()
                interactor.playHaptic(option: .success)
                interactor.trackEvent(event: FoodEvent.moveSuccess)
                interactor.showAppToast(AppToast(style: .success, message: String(localized: "Moved to \(target.plateTitle).")))
                if left.items.isEmpty { router.dismissScreen() }
            } catch {
                interactor.playHaptic(option: .error)
                router.showFailure(String(localized: "Unable to Move Food"), error: error)
                interactor.trackEvent(event: FoodEvent.moveFail(error: error))
            }
        }
    }

    // MARK: - A recipe

    func onMakeRecipePressed() {
        recipe = RecipeDraft(items: meal.items, foods: interactor.foods, recipes: interactor.userRecipeTemplates)
        sheet = .recipe
    }

    func onServingsPressed(_ count: Int) {
        interactor.playHaptic(option: .selection)
        recipe?.addServings(count)
    }

    /// The meal stays as it is: a recipe is for the next time.
    func onSaveRecipePressed() {
        guard !isSaving, let recipe, recipe.canSave else { return }
        isSaving = true
        sheet = nil
        Task {
            defer { isSaving = false }
            interactor.trackEvent(event: FoodEvent.recipeStart)
            do {
                try await interactor.saveRecipeTemplate(recipe.recipe(authorId: logged.authorId))
                interactor.playHaptic(option: .success)
                interactor.trackEvent(event: FoodEvent.recipeSuccess)
                interactor.showAppToast(AppToast(style: .success, message: String(localized: "Saved to your recipes.")))
            } catch {
                interactor.playHaptic(option: .error)
                router.showFailure(String(localized: "Unable to Save Recipe"), error: error)
                interactor.trackEvent(event: FoodEvent.recipeFail(error: error))
            }
        }
    }

    // MARK: - Its own figures

    var canFixFigures: Bool { openFigures != nil }

    private var openFigures: FoodFigures? {
        openFood.flatMap { FoodFigures(item: $0.item, foods: interactor.foods, userId: interactor.currentUser?.userId) }
    }

    func onFixFiguresPressed() {
        guard let openFigures else { return }
        figures = openFigures
        labelNote = nil
        sheet = .figures
    }

    func onFigureTilePressed(_ key: NutrientKey) {
        interactor.playHaptic(option: .selection)
        figures?.open(key)
    }

    func onReachPressed(_ reach: FoodFigures.Reach) {
        interactor.playHaptic(option: .selection)
        figures?.reach = reach
    }

    #if !targetEnvironment(macCatalyst)
    func onReadLabelPressed() {
        interactor.playHaptic(option: .selection)
        isReadingLabel = true
        sheet = nil
    }

    /// The camera is in the foot of this screen, under where the sheet was.
    func onSheetDismissed() {
        guard isReadingLabel else { return }
        isReadingLabel = false
        scan = BarcodeScannerDelegate(
            onLabelRead: { [weak self] in self?.onLabelRead($0) },
            onClose: { [weak self] in
                self?.scan = nil
                self?.sheet = .figures
            }
        )
    }

    func onLabelRead(_ label: FoodModel) {
        guard let figures else { return }
        labelNote = figures.problem(with: label)
        if labelNote == nil { self.figures?.read(label) }
    }
    #endif

    func onSaveFiguresPressed() {
        guard !isSaving, let figures, figures.hasChanges else { return }
        isSaving = true
        sheet = nil
        Task {
            defer { isSaving = false }
            interactor.trackEvent(event: FoodEvent.figuresStart)
            do {
                if let food = figures.fixedFood(now: .now) {
                    try await interactor.saveFood(food)
                }
                if figures.food == nil || figures.reach == .mealToo { try await fixMeal(figures) }
                interactor.playHaptic(option: .success)
                interactor.trackEvent(event: FoodEvent.figuresSuccess)
            } catch {
                interactor.playHaptic(option: .error)
                router.showFailure(String(localized: "Unable to Save Food"), error: error)
                interactor.trackEvent(event: FoodEvent.figuresFail(error: error))
            }
        }
    }

    /// The meal as it is logged gets them, and so does an amount that is waiting for Save.
    private func fixMeal(_ figures: FoodFigures) async throws {
        let id = figures.item.itemId
        var meal = logged
        if let index = meal.items.firstIndex(where: { $0.itemId == id }) {
            meal.items[index] = figures.fixed(meal.items[index])
            try await interactor.addMeal(meal)
        }
        changes.fix(id, with: figures.fixed)
        // The amount on the stage counts from the figures it was opened with.
        if let food = foods.first(where: { $0.id == id }), openFood?.id == id { onFoodPressed(food) }
    }

    // MARK: - Favorites

    /// Nothing typed in without a food behind it can be one.
    var canBeFavourite: Bool { openFood.map { $0.item.sourceType != .quickAdd } ?? false }

    func readFavourite() {
        guard let item = openFood?.item else { return }
        isFavourite = item.sourceType == .recipe
            ? interactor.isFavouriteRecipe(id: item.sourceId)
            : interactor.isFavouriteFood(id: item.sourceId)
    }

    func onFavouritePressed() {
        guard let item = openFood?.item else { return }
        isFavourite.toggle()
        interactor.playHaptic(option: .selection)
        let isOn = isFavourite
        Task {
            do {
                if item.sourceType == .recipe {
                    try await interactor.setFavouriteRecipe(id: item.sourceId, isFavourite: isOn)
                } else {
                    try await interactor.setFavouriteFood(id: item.sourceId, isFavourite: isOn)
                }
                interactor.trackEvent(event: FoodEvent.favouriteSuccess)
            } catch {
                readFavourite()
                router.showFailure(String(localized: "Unable to Update Favorites"), error: error)
                interactor.trackEvent(event: FoodEvent.favouriteFail(error: error))
            }
        }
    }

    enum FoodEvent: LoggableEvent {
        case moveStart
        case moveSuccess
        case moveFail(error: Error)
        case recipeStart
        case recipeSuccess
        case recipeFail(error: Error)
        case figuresStart
        case figuresSuccess
        case figuresFail(error: Error)
        case favouriteSuccess
        case favouriteFail(error: Error)

        var eventName: String {
            switch self {
            case .moveStart:        "MealDetailView_MoveFood_Start"
            case .moveSuccess:      "MealDetailView_MoveFood_Success"
            case .moveFail:         "MealDetailView_MoveFood_Fail"
            case .recipeStart:      "MealDetailView_MakeRecipe_Start"
            case .recipeSuccess:    "MealDetailView_MakeRecipe_Success"
            case .recipeFail:       "MealDetailView_MakeRecipe_Fail"
            default:                foodEventName
            }
        }

        private var foodEventName: String {
            switch self {
            case .figuresStart:     "MealDetailView_FixFigures_Start"
            case .figuresSuccess:   "MealDetailView_FixFigures_Success"
            case .figuresFail:      "MealDetailView_FixFigures_Fail"
            case .favouriteSuccess: "MealDetailView_Favorite_Success"
            default:                "MealDetailView_Favorite_Fail"
            }
        }

        private var error: Error? {
            switch self {
            case .moveFail(let error), .recipeFail(let error), .figuresFail(let error), .favouriteFail(let error): error
            default: nil
            }
        }

        var parameters: [String: Any]? { error?.eventParameters }
        var type: LogType { error == nil ? .analytic : .severe }
    }
}
