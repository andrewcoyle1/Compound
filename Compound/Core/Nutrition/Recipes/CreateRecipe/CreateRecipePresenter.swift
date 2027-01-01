//
//  CreateRecipePresenter.swift
//  Compound
//
//  Created by Andrew Coyle on 26/10/2025.
//

import SwiftUI

/// A new recipe, or a saved one being changed, on one screen.
@Observable
@MainActor
class CreateRecipePresenter {
    private let interactor: CreateRecipeInteractor
    private let router: CreateRecipeRouter
    private let onSaved: ((RecipeTemplateModel) -> Void)?

    /// A saved recipe as it was when this opened.
    private let before: CreateRecipeDraft?

    var draft: CreateRecipeDraft
    /// Which ingredient's amount the keypad is setting.
    private(set) var editing: Int?
    var typing: KeypadEntry?
    var isShowingMethod = false
    var isAddingLink = false
    var isChoosingPicture = false

    /// Set while the recipe is being saved, so a second tap cannot save a second copy.
    private(set) var isSaving = false

    init(interactor: CreateRecipeInteractor, router: CreateRecipeRouter, delegate: CreateRecipeDelegate) {
        self.interactor = interactor
        self.router = router
        onSaved = delegate.onSaved
        let saved = delegate.editing.map { CreateRecipeDraft(editing: $0) }
        before = saved
        draft = saved ?? CreateRecipeDraft(name: delegate.name)
    }

    func onViewAppear() {
        interactor.trackScreenEvent(event: Event.onAppear)
    }

    func onViewDisappear() {
        interactor.trackEvent(event: Event.onDisappear)
    }

    /// It goes on somewhere from here, once it is saved.
    var isHandedOn: Bool { onSaved != nil && !isEditing }

    var isEditing: Bool { before != nil }

    var canSave: Bool { draft.canSave && !isSaving && (!isEditing || hasUnsavedChanges) }

    // MARK: - Its figures

    var caloriesInAll: Double? { draft.nutrients[.calories] }
    var caloriesAServing: Double? { caloriesInAll.map { $0 / max(draft.servings, 1) } }

    // MARK: - What goes in it

    func onAddFoodPressed() {
        stopTyping()
        let now = Date.now
        router.showAddMealView(delegate: AddMealDelegate(
            mealLog: MealLogModel(authorId: interactor.currentUser?.userId ?? "", dayKey: now.dayKey, date: now, items: []),
            onPicked: { [weak self] in self?.onFoodsPicked($0) }
        ))
    }

    func onFoodsPicked(_ items: [MealItemModel]) {
        draft.add(RecipeDraft(items: items, foods: interactor.foods, recipes: interactor.userRecipeTemplates).ingredients)
    }

    func onIngredientPressed(_ index: Int) {
        guard editing != index else { return onTypedPressed() }
        stopTyping()
        guard draft.ingredients.indices.contains(index) else { return }
        editing = index
        typing = KeypadEntry(draft.ingredients[index].amount, fractionDigits: 1, wholeDigits: 5)
    }

    func onTypedPressed() {
        interactor.playHaptic(option: .selection)
        stopTyping()
    }

    /// Keeps what was typed. Nothing of a food takes it out.
    func stopTyping() {
        if let editing, let typing, draft.ingredients.indices.contains(editing), !typing.isFresh {
            if typing.value > 0 {
                draft.ingredients[editing].amount = typing.value
            } else {
                draft.ingredients.remove(at: editing)
            }
        }
        editing = nil
        typing = nil
    }

    func onRemovePressed() {
        interactor.playHaptic(option: .selection)
        if let editing, draft.ingredients.indices.contains(editing) { draft.ingredients.remove(at: editing) }
        editing = nil
        typing = nil
    }

    // MARK: - The rest

    func onMethodPressed() {
        stopTyping()
        if draft.steps.isEmpty { draft.steps = [CreateRecipeDraft.Step()] }
        isShowingMethod = true
    }

    func onAddStepPressed() {
        draft.steps.append(CreateRecipeDraft.Step())
    }

    func onLinkPressed() {
        stopTyping()
        isAddingLink = true
    }

    // MARK: - Its picture

    func onPicturePressed() {
        stopTyping()
        interactor.trackEvent(event: Event.pictureStart)
        isChoosingPicture = true
    }

    func onPicturePicked(_ picture: FoodPicture) {
        interactor.playHaptic(option: .selection)
        interactor.trackEvent(event: Event.pictureChosen(picture))
        draft.picture = picture
        isChoosingPicture = false
    }

    /// Back to its dish, or its plate.
    func onPictureCleared() {
        interactor.playHaptic(option: .selection)
        draft.picture = nil
        isChoosingPicture = false
    }

    // MARK: - Closing it

    /// Anything entered that closing would throw away.
    var hasUnsavedChanges: Bool { before.map { !draft.isSame(as: $0) } ?? !draft.isEmpty }

    /// Closing asks first when there is something to lose.
    func onDismissPressed() {
        guard hasUnsavedChanges else {
            router.dismissScreen()
            return
        }
        let isEditing = isEditing
        router.showConfirmationDialog(
            title: isEditing ? String(localized: "Discard changes?") : String(localized: "Discard this recipe?"),
            subtitle: nil,
            buttons: {
                AnyView(
                    Group {
                        Button(isEditing ? "Discard Changes" : "Discard Recipe", role: .destructive) {
                            self.router.dismissScreen()
                        }
                        Button("Keep Editing", role: .cancel) { }
                    }
                )
            }
        )
    }

    // MARK: - Saving it

    func onSavePressed() {
        stopTyping()
        guard canSave, let userId = interactor.currentUser?.userId, let recipe = draft.recipe(authorId: userId) else { return }
        isSaving = true
        interactor.trackEvent(event: isEditing ? Event.editRecipeStart : Event.createRecipeStart)
        Task {
            defer { isSaving = false }
            do {
                try await interactor.saveRecipeTemplate(recipe)
                interactor.trackEvent(event: isEditing ? Event.editRecipeSuccess : Event.createRecipeSuccess)
                interactor.playHaptic(option: .success)
                router.dismissScreen()
                onSaved?(recipe)
            } catch {
                interactor.trackEvent(event: isEditing ? Event.editRecipeFail(error: error) : Event.createRecipeFail(error: error))
                interactor.playHaptic(option: .error)
                router.showSimpleAlert(
                    title: String(localized: "Unable to Save Recipe"),
                    subtitle: String(localized: "Please check your internet connection and try again.")
                )
            }
        }
    }
}

extension CreateRecipePresenter {
    enum Event: LoggableEvent {
        case onAppear
        case onDisappear
        case pictureStart
        case pictureChosen(FoodPicture)
        case createRecipeStart
        case createRecipeSuccess
        case createRecipeFail(error: Error)
        case editRecipeStart
        case editRecipeSuccess
        case editRecipeFail(error: Error)

        var eventName: String {
            switch self {
            case .onAppear:             "CreateRecipeView_Appear"
            case .onDisappear:          "CreateRecipeView_Disappear"
            case .pictureStart:         "CreateRecipeView_Picture_Start"
            case .pictureChosen:        "CreateRecipeView_Picture_Chosen"
            case .createRecipeStart:    "CreateRecipeView_CreateRecipe_Start"
            case .createRecipeSuccess:  "CreateRecipeView_CreateRecipe_Success"
            case .createRecipeFail:     "CreateRecipeView_CreateRecipe_Fail"
            case .editRecipeStart:      "CreateRecipeView_EditRecipe_Start"
            case .editRecipeSuccess:    "CreateRecipeView_EditRecipe_Success"
            case .editRecipeFail:       "CreateRecipeView_EditRecipe_Fail"
            }
        }

        var parameters: [String: Any]? {
            switch self {
            case .pictureChosen(let picture): ["picture": picture.rawValue]
            case .createRecipeFail(let error), .editRecipeFail(let error): error.eventParameters
            default: nil
            }
        }

        var type: LogType {
            switch self {
            case .createRecipeFail, .editRecipeFail: .severe
            default: .analytic
            }
        }
    }
}
