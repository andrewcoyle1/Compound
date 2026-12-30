//
//  RecipeFlowPresenterTests.swift
//  CompoundUnitTests
//
//  Created by Andrew Coyle on 21/09/2026.
//

import Testing
import Foundation
import SwiftUI
@testable import Compound

/// Starting a recipe: the name, servings and ingredients, before the method.
@MainActor
struct CreateRecipePresenterTests {

    private final class Interactor: SpyGlobalInteractor, CreateRecipeInteractor {
        var currentUser: UserModel? = UserModel(userId: "user-1")
    }

    private final class Router: CreateRecipeRouter {
        let router: AnyRouter = TestRouting.anyRouter
        private(set) var preparationDelegates: [RecipePreparationDelegate] = []
        private(set) var builderDelegates: [IngredientListBuilderDelegate] = []
        func showDevSettingsView() { }

        func showIngredientListBuilderView(delegate: IngredientListBuilderDelegate) {
            builderDelegates.append(delegate)
        }

        func showRecipePreparationView(delegate: RecipePreparationDelegate) {
            preparationDelegates.append(delegate)
        }

    }

    private struct Screen {
        let presenter: CreateRecipePresenter
        let interactor: Interactor
        let router: Router
    }

    private func makeScreen() -> Screen {
        let interactor = Interactor()
        let router = Router()
        return Screen(
            presenter: CreateRecipePresenter(interactor: interactor, router: router),
            interactor: interactor,
            router: router
        )
    }

    private func ingredient(_ name: String, amount: Double = 100) -> RecipeIngredientModel {
        RecipeIngredientModel(
            ingredient: FoodModel(ingredientId: name, name: name),
            amount: amount,
            unit: .grams
        )
    }

    @Test("Test A Recipe Cannot Be Saved Without A Name")
    func testARecipeCannotBeSavedWithoutAName() {
        let screen = makeScreen()
        screen.presenter.recipeName = "   "

        #expect(!screen.presenter.canSave)
    }

    /// Servings are what every figure on the recipe is divided by, so moving on without one would
    /// leave the dish undividable. Next is disabled until both required fields are filled in.
    @Test("Test Moving On Without Servings Goes Nowhere")
    func testMovingOnWithoutServingsGoesNowhere() {
        let screen = makeScreen()
        screen.presenter.recipeName = "Chilli"

        screen.presenter.onNextPressed()

        #expect(!screen.presenter.canSave)
        #expect(screen.router.preparationDelegates.isEmpty)
    }

    /// A recipe with servings but no name used to go through and save with an empty name.
    @Test("Test Moving On Without A Name Goes Nowhere")
    func testMovingOnWithoutANameGoesNowhere() {
        let screen = makeScreen()
        screen.presenter.servingQuantity = 4

        screen.presenter.onNextPressed()

        #expect(!screen.presenter.canSave)
        #expect(screen.router.preparationDelegates.isEmpty)
    }

    /// Closing asks first only when something has been entered.
    @Test("Test Only An Edited Recipe Has Something To Lose")
    func testOnlyAnEditedRecipeHasSomethingToLose() {
        let screen = makeScreen()
        let untouched = screen.presenter.hasUnsavedChanges
        screen.presenter.ingredients = [ingredient("Mince")]

        #expect(!untouched)
        #expect(screen.presenter.hasUnsavedChanges)
    }

    /// An added ingredient can be taken out again.
    @Test("Test An Ingredient Can Be Removed")
    func testAnIngredientCanBeRemoved() {
        let screen = makeScreen()
        screen.presenter.ingredients = [ingredient("Mince"), ingredient("Beans")]

        screen.presenter.onDeleteIngredients(at: IndexSet(integer: 0))

        #expect(screen.presenter.ingredients.map(\.name) == ["Beans"])
    }

    @Test("Test The Recipe Details Reach The Method Step")
    func testTheRecipeDetailsReachTheMethodStep() {
        let screen = makeScreen()
        screen.presenter.recipeName = "chilli con carne"
        screen.presenter.servingQuantity = 4
        screen.presenter.recipeTotalWeight = 1200
        screen.presenter.ingredients = [ingredient("Mince")]

        screen.presenter.onNextPressed()

        let passed = screen.router.preparationDelegates.first
        #expect(passed?.servingQuantity == 4)
        #expect(passed?.recipeTotalWeight == 1200)
        #expect(passed?.ingredients.map(\.name) == ["Mince"])
    }

    /// Names are capitalised on the way through, so the library does not fill with the same dish
    /// spelled three ways.
    @Test("Test The Recipe Name Is Capitalised")
    func testTheRecipeNameIsCapitalised() {
        let screen = makeScreen()
        screen.presenter.recipeName = "chilli con carne"
        screen.presenter.servingQuantity = 4

        screen.presenter.onNextPressed()

        #expect(screen.router.preparationDelegates.first?.recipeName == "Chilli Con Carne")
    }

    /// Total weight is optional, and its absence travels as zero, which the method step reads as
    /// "not given".
    @Test("Test An Absent Total Weight Travels As Zero")
    func testAnAbsentTotalWeightTravelsAsZero() {
        let screen = makeScreen()
        screen.presenter.recipeName = "Chilli"
        screen.presenter.servingQuantity = 4

        screen.presenter.onNextPressed()

        #expect(screen.router.preparationDelegates.first?.recipeTotalWeight == 0)
    }

    // MARK: - Building the ingredient list

    @Test("Test A Confirmed Ingredient Joins The List")
    func testAConfirmedIngredientJoinsTheList() {
        let screen = makeScreen()

        screen.presenter.onAddIngredientPressed()
        screen.router.builderDelegates.first?.onRecipeIngredientConfirmed?(ingredient("Mince"))

        #expect(screen.presenter.ingredients.map(\.name) == ["Mince"])
    }

    /// Confirming the same food again changes its amount rather than adding it twice — the
    /// builder is how an amount is edited as well as set.
    @Test("Test Reconfirming An Ingredient Replaces It")
    func testReconfirmingAnIngredientReplacesIt() {
        let screen = makeScreen()
        screen.presenter.onAddIngredientPressed()
        let confirm = screen.router.builderDelegates.first?.onRecipeIngredientConfirmed ?? nil

        confirm?(ingredient("Mince", amount: 100))
        confirm?(ingredient("Mince", amount: 400))

        #expect(screen.presenter.ingredients.count == 1)
        #expect(screen.presenter.ingredients.first?.amount == 400)
    }

    /// The header used to say "0 g" whatever was listed.
    @Test("Test The Ingredient Weight Adds Up The Weighed Ingredients")
    func testTheIngredientWeightAddsUpTheWeighedIngredients() {
        let screen = makeScreen()
        #expect(screen.presenter.ingredientsWeightText == nil)

        var milk = ingredient("Milk", amount: 250)
        milk.unit = .milliliters
        screen.presenter.ingredients = [ingredient("Mince", amount: 400), ingredient("Beans", amount: 120), milk]

        #expect(screen.presenter.ingredientsWeightText == String(localized: "Weight of ingredients is \(Format.grams(520))"))
    }

    /// The builder is told what is already chosen so it can show those as selected.
    @Test("Test The Builder Is Told What Is Already Chosen")
    func testTheBuilderIsToldWhatIsAlreadyChosen() {
        let screen = makeScreen()
        screen.presenter.ingredients = [ingredient("Mince"), ingredient("Beans")]

        screen.presenter.onAddIngredientPressed()

        let selected = screen.router.builderDelegates.first?.selectedFoods ?? []
        #expect(selected.map(\.name) == ["Mince", "Beans"])
    }
}

/// The recipe list and a recipe's own screen.
@MainActor
struct RecipeDetailPresenterTests {

    private final class DetailInteractor: SpyGlobalInteractor, RecipeDetailInteractor {
        var currentUser: UserModel? = UserModel(userId: "user-1")
        var favouriteIds: Set<String> = []
        var setFavouriteError: Error?
        private(set) var setCalls: [(String, Bool)] = []

        func isFavouriteRecipe(id: String) -> Bool {
            favouriteIds.contains(id)
        }

        func setFavouriteRecipe(id: String, isFavourite: Bool) async throws {
            setCalls.append((id, isFavourite))
            if let setFavouriteError { throw setFavouriteError }
        }

        func deleteRecipeTemplate(id: String) async throws { }
    }

    private final class DetailRouter: RecipeDetailRouter {
        let router: AnyRouter = TestRouting.anyRouter
        private(set) var startDelegates: [RecipeStartDelegate] = []

        func showDevSettingsView() { }

        func showStartRecipeView(delegate: RecipeStartDelegate) {
            startDelegates.append(delegate)
        }
    }

    private final class ListInteractor: SpyGlobalInteractor, RecipesInteractor { }

    private final class ListRouter: RecipesRouter {
        private(set) var detailDelegates: [RecipeDetailDelegate] = []
        private(set) var createCount = 0

        func showRecipeDetailView(delegate: RecipeDetailDelegate) {
            detailDelegates.append(delegate)
        }

        func showSimpleAlert(title: String, subtitle: String?) { }

        func showCreateRecipeView() {
            createCount += 1
        }
    }

    private func recipe() -> RecipeTemplateModel {
        RecipeTemplateModel.newRecipeTemplate(name: "Chilli", authorId: "user-1")
    }

    @Test("Test A Recipes Favourite State Is Read On Appear")
    func testARecipesFavouriteStateIsReadOnAppear() {
        let interactor = DetailInteractor()
        let dish = recipe()
        interactor.favouriteIds = [dish.id]
        let presenter = RecipeDetailPresenter(interactor: interactor, router: DetailRouter())

        presenter.onViewAppear(delegate: RecipeDetailDelegate(recipeTemplate: dish))

        #expect(presenter.isFavourited)
    }

    /// The star flips at once rather than waiting on the write, which is what makes it feel
    /// instant.
    @Test("Test Favouriting Flips Immediately And Is Written")
    func testFavouritingFlipsImmediatelyAndIsWritten() async {
        let interactor = DetailInteractor()
        let dish = recipe()
        let presenter = RecipeDetailPresenter(interactor: interactor, router: DetailRouter())

        presenter.onFavouritePressed(delegate: RecipeDetailDelegate(recipeTemplate: dish))

        #expect(presenter.isFavourited)
        await TestManagers.eventually { !interactor.setCalls.isEmpty }
        #expect(interactor.setCalls.first?.0 == dish.id)
        #expect(interactor.setCalls.first?.1 == true)
    }

    /// And flips back if the write fails, so the star never claims a favourite that was not saved.
    @Test("Test A Failed Favourite Flips Back")
    func testAFailedFavouriteFlipsBack() async {
        let interactor = DetailInteractor()
        interactor.setFavouriteError = URLError(.networkConnectionLost)
        let presenter = RecipeDetailPresenter(interactor: interactor, router: DetailRouter())

        presenter.onFavouritePressed(delegate: RecipeDetailDelegate(recipeTemplate: recipe()))
        await TestManagers.eventually { !presenter.isFavourited }

        #expect(!presenter.isFavourited)
    }

    @Test("Test Unfavouriting Writes The Removal")
    func testUnfavouritingWritesTheRemoval() async {
        let interactor = DetailInteractor()
        let dish = recipe()
        interactor.favouriteIds = [dish.id]
        let presenter = RecipeDetailPresenter(interactor: interactor, router: DetailRouter())
        presenter.onViewAppear(delegate: RecipeDetailDelegate(recipeTemplate: dish))

        presenter.onFavouritePressed(delegate: RecipeDetailDelegate(recipeTemplate: dish))
        await TestManagers.eventually { !interactor.setCalls.isEmpty }

        #expect(!presenter.isFavourited)
        #expect(interactor.setCalls.first?.1 == false)
    }

    @Test("Test Each Ingredient Unit Has A Display Name")
    func testEachIngredientUnitHasADisplayName() {
        let presenter = RecipeDetailPresenter(interactor: DetailInteractor(), router: DetailRouter())

        #expect(presenter.displayUnit(.grams) == "g")
        #expect(presenter.displayUnit(.milliliters) == "ml")
        #expect(presenter.displayUnit(.units) == "units")
    }

    @Test("Test Starting A Recipe Opens It")
    func testStartingARecipeOpensIt() {
        let router = DetailRouter()
        let presenter = RecipeDetailPresenter(interactor: DetailInteractor(), router: router)

        presenter.onStartRecipePressed(recipe: recipe())

        #expect(router.startDelegates.first?.recipe.name == "Chilli")
    }

    @Test("Test Pressing A Recipe In The List Opens Its Detail")
    func testPressingARecipeInTheListOpensItsDetail() {
        let router = ListRouter()
        let presenter = RecipesPresenter(interactor: ListInteractor(), router: router)

        presenter.onRecipePressed(recipe: recipe())

        #expect(router.detailDelegates.first?.recipeTemplate.name == "Chilli")
    }

    @Test("Test Appearing In The List Is Tracked As A Screen View")
    func testAppearingInTheListIsTrackedAsAScreenView() {
        let interactor = ListInteractor()
        let presenter = RecipesPresenter(interactor: interactor, router: ListRouter())

        presenter.onViewAppear()

        #expect(interactor.trackedScreenEventNames == ["RecipesView_Appear"])
    }
}
