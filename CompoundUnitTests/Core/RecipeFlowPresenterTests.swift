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

/// Putting a recipe together.
@MainActor
struct CreateRecipePresenterTests {

    private final class Interactor: SpyGlobalInteractor, CreateRecipeInteractor {
        var currentUser: UserModel? = UserModel(userId: "user-1")
        var foods: [FoodModel] = FoodModel.mocks
        var userRecipeTemplates: [RecipeTemplateModel] = []
        private(set) var saved: [RecipeTemplateModel] = []
        var saveError: Error?

        func saveRecipeTemplate(_ recipe: RecipeTemplateModel) async throws {
            if let saveError { throw saveError }
            saved.append(recipe)
        }
    }

    private final class Router: CreateRecipeRouter {
        let router: AnyRouter = TestRouting.anyRouter
        private(set) var pickers: [AddMealDelegate] = []
        private(set) var alertTitles: [String] = []
        func showAddMealView(delegate: AddMealDelegate) { pickers.append(delegate) }
        func showSimpleAlert(title: String, subtitle: String?) { alertTitles.append(title) }
    }

    private struct Screen {
        let presenter: CreateRecipePresenter
        let interactor: Interactor
        let router: Router
    }

    private func makeScreen(_ delegate: CreateRecipeDelegate = CreateRecipeDelegate()) -> Screen {
        let interactor = Interactor()
        let router = Router()
        return Screen(
            presenter: CreateRecipePresenter(interactor: interactor, router: router, delegate: delegate),
            interactor: interactor,
            router: router
        )
    }

    private func ingredient(_ name: String, amount: Double = 100, calories: Double = 200) -> RecipeIngredientModel {
        RecipeIngredientModel(
            ingredient: FoodModel(ingredientId: name, name: name, nutrients: [.calories: calories]),
            amount: amount,
            unit: .grams
        )
    }

    @Test("Test A Recipe Cannot Be Saved Without A Name Or Anything In It")
    func testARecipeCannotBeSavedWithoutAName() {
        let presenter = makeScreen().presenter
        presenter.draft.name = "   "
        #expect(!presenter.canSave)
        presenter.draft.name = "Chili"
        #expect(!presenter.canSave)
        presenter.draft.add([ingredient("Mince")])
        #expect(presenter.canSave)
    }

    /// Closing asks first only when something has been entered.
    @Test("Test Only An Edited Recipe Has Something To Lose")
    func testOnlyAnEditedRecipeHasSomethingToLose() {
        let presenter = makeScreen().presenter
        let untouched = presenter.hasUnsavedChanges
        presenter.draft.add([ingredient("Mince")])
        #expect(!untouched)
        #expect(presenter.hasUnsavedChanges)
    }

    @Test("Test Picked Foods Go In, And The Same One Twice Is Once")
    func testPickedFoodsGoIn() {
        let screen = makeScreen()
        screen.presenter.onAddFoodPressed()
        let picked = screen.router.pickers.first?.onPicked
        picked?([FoodModel.mockRolledOats.mealItem(amount: 80), FoodModel.mockWholeMilk.mealItem(amount: 200)])
        picked?([FoodModel.mockRolledOats.mealItem(amount: 20)])

        #expect(screen.router.pickers.first?.mealLog.items.isEmpty == true)
        #expect(screen.presenter.draft.ingredients.map(\.name) == ["Rolled Oats", "Whole Milk"])
        #expect(screen.presenter.draft.ingredients.map(\.amount) == [100, 200])
        #expect(screen.presenter.draft.ingredients.map(\.unit) == [.grams, .milliliters])
    }

    @Test("Test An Amount Is Typed, And Nothing Of A Food Takes It Out")
    func testAnAmountIsTyped() {
        let presenter = makeScreen().presenter
        presenter.draft.add([ingredient("Mince"), ingredient("Beans")])

        presenter.onIngredientPressed(0)
        presenter.typing?.press(.digit(4))
        presenter.typing?.press(.digit(0))
        presenter.typing?.press(.digit(0))
        // Going on to another keeps what was typed for this one.
        presenter.onIngredientPressed(1)
        #expect(presenter.draft.ingredients.first?.amount == 400)

        presenter.typing?.press(.digit(0))
        presenter.onTypedPressed()
        #expect(presenter.draft.ingredients.map(\.name) == ["Mince"])
        #expect(presenter.editing == nil)
    }

    @Test("Test A Serving Is The Pot Divided")
    func testAServingIsThePotDivided() {
        let presenter = makeScreen().presenter
        #expect(presenter.caloriesAServing == nil)
        presenter.draft.add([ingredient("Mince", amount: 500), ingredient("Beans", amount: 100)])
        presenter.draft.servings = 4
        #expect(presenter.caloriesInAll == 1200)
        #expect(presenter.caloriesAServing == 300)
    }

    @Test("Test A Picture Can Be Picked And Put Back")
    func testPicture() async {
        let screen = makeScreen(CreateRecipeDelegate(name: "Eggs and Rice"))
        screen.presenter.draft.add([ingredient("Rice"), ingredient("Eggs", amount: 150)])
        #expect(screen.presenter.draft.shownPicture == .plate([.eggs, .rice]))

        screen.presenter.onPicturePressed()
        #expect(screen.presenter.isChoosingPicture)
        screen.presenter.onPicturePicked(.stirFry)
        #expect(!screen.presenter.isChoosingPicture)
        #expect(screen.presenter.draft.shownPicture == .dish(.stirFry))

        screen.presenter.onPictureCleared()
        #expect(screen.presenter.draft.shownPicture == .plate([.eggs, .rice]))

        screen.presenter.onPicturePicked(.stirFry)
        screen.presenter.onSavePressed()
        await TestManagers.eventually { !screen.interactor.saved.isEmpty }
        #expect(screen.interactor.saved.first?.picture == "stirFry")
    }

    /// An empty row in the method is one nobody wrote, not a step.
    @Test("Test What Is Saved")
    func testWhatIsSaved() async {
        var handedOn: [RecipeTemplateModel] = []
        let screen = makeScreen(CreateRecipeDelegate(name: " BBQ Beans ", onSaved: { handedOn.append($0) }))
        screen.presenter.draft.add([ingredient("Beans")])
        screen.presenter.draft.servings = 3
        screen.presenter.draft.steps = [.init(text: "Soak"), .init(text: "  "), .init(text: "Simmer")]
        screen.presenter.draft.prepMinutes = 10
        screen.presenter.draft.cookedWeight = 0
        screen.presenter.draft.link = "  "

        screen.presenter.onSavePressed()
        screen.presenter.onSavePressed()
        await TestManagers.eventually { !handedOn.isEmpty }

        let saved = screen.interactor.saved.first
        #expect(screen.interactor.saved.count == 1)
        #expect(saved?.name == "BBQ Beans")
        #expect(saved?.authorId == "user-1")
        #expect(saved?.servingQuantity == 3)
        #expect(saved?.preparationSteps == ["Soak", "Simmer"])
        #expect(saved?.prepTimeMins == 10)
        #expect(saved?.totalWeight == nil)
        #expect(saved?.sourceURL == nil)
        #expect(handedOn.first?.id == saved?.id)
        #expect(screen.interactor.playedHaptics.map { "\($0)" } == ["success"])
    }

    @Test("Test A Failed Save Says So And Can Be Tried Again")
    func testAFailedSaveSaysSo() async {
        let screen = makeScreen(CreateRecipeDelegate(name: "Chili"))
        screen.presenter.draft.add([ingredient("Beans")])
        screen.interactor.saveError = URLError(.unknown)
        screen.presenter.onSavePressed()
        await TestManagers.eventually { !screen.router.alertTitles.isEmpty && !screen.presenter.isSaving }
        #expect(screen.presenter.canSave)
        #expect(screen.interactor.trackedEventNames.contains("CreateRecipeView_CreateRecipe_Fail"))
    }
}

/// A recipe's own screen.
@MainActor
struct RecipeDetailPresenterTests {

    private final class DetailInteractor: SpyGlobalInteractor, RecipeDetailInteractor {
        var currentUser: UserModel? = UserModel(userId: "user-1")
        var userRecipeTemplates: [RecipeTemplateModel] = []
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

        var userMeals: [MealLogModel] = []
        private(set) var added: [MealLogModel] = []
        func addMeal(_ meal: MealLogModel) async throws { added.append(meal) }
    }

    private final class DetailRouter: RecipeDetailRouter {
        let router: AnyRouter = TestRouting.anyRouter
        func showCreateRecipeView(delegate: CreateRecipeDelegate) { }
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

    @Test("Test It Opens On What Was Logged Last And Logs What It Shows")
    func testItOpensOnWhatWasLoggedLast() async {
        let interactor = DetailInteractor()
        let dish = RecipeTemplateModel.mock
        let date = Date(timeIntervalSince1970: 1_790_000_000)
        let presenter = RecipeDetailPresenter(interactor: interactor, router: DetailRouter())
        #expect(presenter.servings(recipe: dish) == 1)

        interactor.userMeals = [MealLogModel(authorId: "user-1", dayKey: date.dayKey, date: date, items: [dish.mealItem(servings: 2)])]
        #expect(presenter.servings(recipe: dish) == 2)

        presenter.onMorePressed(recipe: dish)
        presenter.onLogPressed(recipe: dish)
        presenter.onLogPressed(recipe: dish)
        await TestManagers.eventually { !presenter.isLogging }

        #expect(interactor.added.count == 1)
        #expect(interactor.added.first?.items.last?.amount == 2.5)
        #expect(interactor.shownToasts.count == 1)
    }

    @Test("Test A Recipe's Time Says As Much As Is Known")
    func testARecipesTime() {
        func recipe(prep: Double?, cook: Double?) -> RecipeTemplateModel {
            .newRecipeTemplate(name: "Chili", authorId: "me", prepTimeMins: prep, cookTimeMins: cook)
        }
        #expect(recipe(prep: nil, cook: nil).timing == nil)
        #expect(recipe(prep: 0, cook: nil).totalMinutes == nil)
        #expect(recipe(prep: 15, cook: nil).totalMinutes == 15)
        #expect(recipe(prep: 15, cook: 20).totalMinutes == 35)
        #expect(recipe(prep: 15, cook: .infinity).totalMinutes == 15)
    }
}
