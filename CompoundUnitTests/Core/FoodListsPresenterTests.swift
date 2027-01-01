//
//  FoodListsPresenterTests.swift
//  CompoundUnitTests
//

import Foundation
import SwiftUI
import Testing
@testable import Compound

/// What was logged last time, for the one tap that logs it again.
@MainActor
struct LoggedBeforeTests {

    private func meal(_ items: [MealItemModel], daysAgo: Int) -> MealLogModel {
        let date = Date(timeIntervalSince1970: 1_790_000_000 - Double(daysAgo) * 86_400)
        return MealLogModel(authorId: "me", dayKey: date.dayKey, date: date, items: items)
    }

    @Test("Test It Goes By The Latest Meal, Whatever Their Order")
    func testItGoesByTheLatestMeal() {
        let oats = FoodModel.mockRolledOats
        let logged = LoggedBefore(meals: [
            meal([oats.mealItem(amount: 60)], daysAgo: 1),
            meal([oats.mealItem(amount: 90)], daysAgo: 5)
        ])

        #expect(logged.item(of: .food(oats)).amount == 60)
        #expect(logged.times[RecentPick.food(oats).foodKey] == 2)
    }

    @Test("Test A Food Never Logged Starts At Its Own Portion")
    func testAFoodNeverLoggedStartsAtItsPortion() {
        let banana = FoodModel.mockBanana
        #expect(LoggedBefore().item(of: .food(banana)).calories == banana.quickAddItem(lastLoggedIn: []).calories)
        #expect(LoggedBefore().item(of: .recipe(.mock)).amount == 1)
    }

    @Test("Test Twice In One Meal Is Once")
    func testTwiceInOneMealIsOnce() {
        let oats = FoodModel.mockRolledOats
        let logged = LoggedBefore(meals: [meal([oats.mealItem(amount: 60), oats.mealItem(amount: 20)], daysAgo: 0)])
        #expect(logged.times[RecentPick.food(oats).foodKey] == 1)
    }
}

@MainActor
struct FoodsPresenterTests {

    private final class Interactor: SpyGlobalInteractor, FoodsInteractor {
        var currentUser: UserModel? = UserModel(userId: "user-1")
        var foods: [FoodModel] = FoodModel.mocks
        var userMeals: [MealLogModel] = []
        var foodLogSettings = FoodLogSettings(authorId: "user-1")
        private(set) var added: [MealLogModel] = []
        var addError: Error?

        func addMeal(_ meal: MealLogModel) async throws {
            if let addError { throw addError }
            added.append(meal)
        }

        private(set) var favourited: [String: Bool] = [:]
        private(set) var deletedIds: [String] = []
        var deleteError: Error?
        func setFavouriteFood(id: String, isFavourite: Bool) async throws { favourited[id] = isFavourite }
        func deleteFood(ingredientId: String) async throws {
            if let deleteError { throw deleteError }
            deletedIds.append(ingredientId)
        }

        private(set) var saved: [FoodModel] = []
        var saveError: Error?

        func saveFood(_ ingredient: FoodModel) async throws {
            if let saveError { throw saveError }
            saved.append(ingredient)
        }
    }

    private final class Router: FoodsRouter {
        let router: AnyRouter = TestRouting.anyRouter
        private(set) var amounts: [FoodAmountDelegate] = []
        private(set) var created: [CreateFoodDelegate] = []
        private(set) var alertTitles: [String] = []

        func showFoodAmountView(delegate: FoodAmountDelegate) { amounts.append(delegate) }
        func showCreateFoodView(delegate: CreateFoodDelegate) { created.append(delegate) }
        func showAlert(title: String, subtitle: String?, buttons: (@Sendable () -> AnyView)?) { alertTitles.append(title) }
        func showSimpleAlert(title: String, subtitle: String?) { alertTitles.append(title) }
    }

    private struct Screen {
        let presenter: FoodsPresenter
        let interactor: Interactor
        let router: Router
    }

    private func makeScreen(_ change: (Interactor) -> Void = { _ in }) -> Screen {
        let interactor = Interactor()
        change(interactor)
        let router = Router()
        return Screen(presenter: FoodsPresenter(interactor: interactor, router: router), interactor: interactor, router: router)
    }

    @Test("Test The Foods Go By Name And Are Found By Name Or Brand")
    func testFoodsAreFoundByNameOrBrand() {
        let presenter = makeScreen().presenter
        #expect(presenter.entries.map(\.food.name) == FoodModel.mocks.map(\.name).sorted())
        presenter.searchText = " dunnes "
        #expect(presenter.entries.map(\.food.name) == ["Rolled Oats"])
        presenter.searchText = "nothing like it"
        #expect(presenter.entries.isEmpty)
    }

    @Test("Test Branded Foods Follow The Setting")
    func testBrandedFoodsFollowTheSetting() {
        let presenter = makeScreen { $0.foodLogSettings.showBrandedFoods = false }.presenter
        #expect(!presenter.entries.contains { $0.food.name == "Rolled Oats" })
    }

    @Test("Test Most Eaten Goes By How Often")
    func testMostEatenGoesByHowOften() {
        let date = Date(timeIntervalSince1970: 1_790_000_000)
        func meal(_ foods: [FoodModel]) -> MealLogModel {
            MealLogModel(authorId: "me", dayKey: date.dayKey, date: date, items: foods.map { $0.mealItem(amount: 100) })
        }
        let presenter = makeScreen { $0.userMeals = [meal([.mockBanana]), meal([.mockBanana, .mockRolledOats])] }.presenter
        presenter.filter = .mostEaten
        #expect(presenter.entries.map(\.food.name) == ["Banana", "Rolled Oats"])
    }

    @Test("Test The Plus Logs What The Plate Says")
    func testThePlusLogsWhatThePlateSays() async throws {
        let screen = makeScreen()
        let entry = try #require(screen.presenter.entries.first)

        screen.presenter.onLogPressed(entry)
        screen.presenter.onLogPressed(entry)
        await TestManagers.eventually { !screen.presenter.isLogging }

        #expect(screen.interactor.added.count == 1)
        #expect(screen.interactor.added.first?.items.last?.nutrients == entry.item.nutrients)
        #expect(screen.interactor.shownToasts.count == 1)
        #expect(screen.interactor.trackedEventNames.contains("FoodsView_Log_Success"))
    }

    @Test("Test A Failed Log Says Nothing Was Logged")
    func testAFailedLogShowsNoToast() async throws {
        let screen = makeScreen { $0.addError = URLError(.unknown) }
        screen.presenter.onLogPressed(try #require(screen.presenter.entries.first))
        await TestManagers.eventually { !screen.presenter.isLogging }
        #expect(screen.interactor.shownToasts.isEmpty)
        #expect(screen.interactor.trackedEventNames.contains("FoodsView_Log_Fail"))
    }

    // MARK: - A long press

    @Test("Test A Long Press Edits, Stars Or Deletes A Food Of Theirs")
    func testALongPressOnTheirs() async throws {
        let screen = makeScreen { $0.foods = [self.garlic([.calories: 98])] }
        let entry = try #require(screen.presenter.entries.first)
        let actions = screen.presenter.actions(for: entry)

        actions.onEdit?()
        #expect(screen.router.created.first?.editing?.id == "garlic")
        actions.onFavourite?()
        await TestManagers.eventually { screen.interactor.favourited == ["garlic": true] }
        actions.onDelete?()
        #expect(screen.router.alertTitles == ["Delete Food"])
        #expect(screen.interactor.deletedIds.isEmpty)
        await screen.presenter.delete(entry.food)
        #expect(screen.interactor.deletedIds == ["garlic"])
    }

    @Test("Test A Food Of Someone Else's Can Only Be Starred")
    func testALongPressOnSomeoneElses() throws {
        let screen = makeScreen { $0.foods = [self.garlic(by: "someone", [.calories: 98])] }
        let actions = screen.presenter.actions(for: try #require(screen.presenter.entries.first))
        #expect(actions.onEdit == nil)
        #expect(actions.onDelete == nil)
        #expect(actions.onFavourite != nil)
    }

    @Test("Test A Failed Delete Says So")
    func testAFailedDeleteSaysSo() async {
        let screen = makeScreen { $0.deleteError = URLError(.unknown) }
        await screen.presenter.delete(garlic())
        #expect(screen.router.alertTitles == ["Failed to delete food"])
        #expect(screen.interactor.trackedEventNames.contains("FoodsView_Delete_Fail"))
    }

    // MARK: - Saved without figures

    private func garlic(by author: String? = "user-1", _ nutrients: NutrientMap = [:]) -> FoodModel {
        FoodModel(ingredientId: "garlic", authorId: author, name: "Garlic", measurementMethod: .weight, nutrients: nutrients)
    }

    @Test("Test Only The User's Own Food With No Calories Asks For Them")
    func testOnlyAnEmptyFoodOfTheirsAsks() {
        func asks(_ food: FoodModel) -> Bool? { makeScreen { $0.foods = [food] }.presenter.entries.first?.asksForCalories }
        #expect(asks(garlic()) == true)
        #expect(asks(garlic([.protein: 8])) == true)
        #expect(asks(garlic([.calories: 98])) == false)
        #expect(asks(garlic([.calories: 0])) == false)
        #expect(asks(garlic(by: "someone")) == false)
        #expect(asks(garlic(by: nil)) == false)
    }

    @Test("Test Figures Typed In Are Saved On The Food")
    func testFiguresTypedInAreSaved() async throws {
        let screen = makeScreen { $0.foods = [self.garlic([.sodiumMg: 17])] }
        let presenter = screen.presenter
        presenter.onEntryPressed(try #require(presenter.entries.first))
        #expect(presenter.isAddingFigures)
        #expect(screen.router.amounts.isEmpty)
        #expect(presenter.figures?.open == .calories)

        presenter.onFigurePressed(.protein)
        presenter.onFigureTyped(KeypadEntry(7.9, fractionDigits: 1))
        #expect(!presenter.canSaveFigures)
        presenter.onFigurePressed(.calories)
        presenter.onFigureTyped(KeypadEntry(98, fractionDigits: 0))
        #expect(presenter.canSaveFigures)
        presenter.onSaveFiguresPressed()
        presenter.onSaveFiguresPressed()
        await TestManagers.eventually { !presenter.isSaving }

        #expect(screen.interactor.saved.count == 1)
        #expect(screen.interactor.saved.first?.ingredientId == "garlic")
        #expect(screen.interactor.saved.first?.nutrients == [.calories: 98, .protein: 7.9, .sodiumMg: 17])
        #expect(screen.interactor.added.isEmpty)
        #expect(!presenter.isAddingFigures)
    }

    @Test("Test A Food With Its Figures Opens Its Amount")
    func testAFoodWithFiguresOpensItsAmount() throws {
        let screen = makeScreen { $0.foods = [self.garlic([.calories: 98])] }
        screen.presenter.onEntryPressed(try #require(screen.presenter.entries.first))
        #expect(!screen.presenter.isAddingFigures)
        #expect(screen.router.amounts.count == 1)
    }

    @Test("Test A Label Fills Them In Once The Sheet Has Made Room For The Camera")
    func testALabelFillsThemIn() throws {
        let screen = makeScreen { $0.foods = [self.garlic()] }
        let presenter = screen.presenter
        presenter.onEntryPressed(try #require(presenter.entries.first))

        presenter.onReadLabelPressed()
        #expect(!presenter.isAddingFigures)
        #expect(presenter.scan == nil)
        presenter.onFiguresDismissed()
        let scanner = try #require(presenter.scan)

        scanner.onLabelRead?(FoodModel(name: "Drink", measurementMethod: .volume, nutrients: [.calories: 40]))
        #expect(presenter.labelNote != nil)
        #expect(presenter.figures?.hasChanges == false)

        scanner.onLabelRead?(FoodModel(name: "Label", measurementMethod: .weight, nutrients: [.calories: 98]))
        scanner.onClose?()
        #expect(presenter.labelNote == nil)
        #expect(presenter.isAddingFigures)
        #expect(presenter.canSaveFigures)
    }

    @Test("Test A New Food Takes The Name Searched For")
    func testANewFoodTakesTheNameSearchedFor() {
        let screen = makeScreen()
        screen.presenter.searchText = " nan's bread "
        screen.presenter.onCreatePressed()
        #expect(screen.router.created.first?.name == "nan's bread")
    }

    @Test("Test What The Scanner Finds Opens As The Camera Goes")
    func testWhatTheScannerFindsOpensAsTheCameraGoes() throws {
        let screen = makeScreen()
        screen.presenter.onScanPressed()
        let scanner = try #require(screen.presenter.scan)
        scanner.onFoodFound?(.mockBanana)
        scanner.onClose?()
        #expect(screen.presenter.scan == nil)
        #expect(screen.router.amounts.count == 1)

        screen.presenter.onPhotographLabelPressed()
        let label = try #require(screen.presenter.scan)
        label.onLabelRead?(.mockGreekYogurt)
        label.onClose?()
        #expect(screen.presenter.scan == nil)
        #expect(screen.router.created.first?.label?.name == "Greek Yogurt")
    }

    @Test("Test Closing The Scanner Opens Nothing")
    func testClosingTheScannerOpensNothing() {
        let screen = makeScreen()
        screen.presenter.onScanPressed()
        screen.presenter.scan?.onClose?()
        #expect(screen.presenter.scan == nil)
        #expect(screen.router.amounts.isEmpty)
    }
}

@MainActor
struct RecipesPresenterTests {

    private final class Interactor: SpyGlobalInteractor, RecipesInteractor {
        var currentUser: UserModel? = UserModel(userId: "user-1")
        var userRecipeTemplates: [RecipeTemplateModel] = []
        var userMeals: [MealLogModel] = []
        var foodLogSettings = FoodLogSettings(authorId: "user-1")
        private(set) var added: [MealLogModel] = []
        func addMeal(_ meal: MealLogModel) async throws { added.append(meal) }
        private(set) var favourited: [String: Bool] = [:]
        private(set) var deletedIds: [String] = []
        func setFavouriteRecipe(id: String, isFavourite: Bool) async throws { favourited[id] = isFavourite }
        func deleteRecipeTemplate(id: String) async throws { deletedIds.append(id) }
    }

    private final class Router: RecipesRouter {
        let router: AnyRouter = TestRouting.anyRouter
        private(set) var details: [RecipeDetailDelegate] = []
        private(set) var created: [CreateRecipeDelegate] = []
        func showRecipeDetailView(delegate: RecipeDetailDelegate) { details.append(delegate) }
        func showCreateRecipeView(delegate: CreateRecipeDelegate) { created.append(delegate) }
        private(set) var alertTitles: [String] = []
        func showAlert(title: String, subtitle: String?, buttons: (@Sendable () -> AnyView)?) { alertTitles.append(title) }
    }

    private func recipe(_ name: String, prep: Double? = nil, cook: Double? = nil, with food: FoodModel = .mockRolledOats) -> RecipeTemplateModel {
        RecipeTemplateModel.newRecipeTemplate(
            name: name,
            authorId: "user-1",
            ingredients: [RecipeIngredientModel(ingredient: food, amount: 200)],
            servingQuantity: 4,
            prepTimeMins: prep,
            cookTimeMins: cook
        )
    }

    private struct Screen {
        let presenter: RecipesPresenter
        let interactor: Interactor
        let router: Router
    }

    private func makeScreen(_ recipes: [RecipeTemplateModel]) -> Screen {
        let interactor = Interactor()
        interactor.userRecipeTemplates = recipes
        let router = Router()
        return Screen(presenter: RecipesPresenter(interactor: interactor, router: router), interactor: interactor, router: router)
    }

    @Test("Test Quickest Goes By Its Whole Time And Leaves Out The Untimed")
    func testQuickest() {
        let presenter = makeScreen([
            recipe("Ragù", prep: 20, cook: 60), recipe("Oats", prep: 5), recipe("Soup"), recipe("Chili", prep: 15, cook: 20)
        ]).presenter
        #expect(presenter.entries.map(\.recipe.name) == ["Chili", "Oats", "Ragù", "Soup"])
        presenter.filter = .quickest
        #expect(presenter.entries.map(\.recipe.name) == ["Oats", "Chili", "Ragù"])
    }

    @Test("Test A Recipe Is Found By What Is In It")
    func testFoundByIngredient() {
        let presenter = makeScreen([recipe("Smoothie", with: .mockBanana), recipe("Porridge")]).presenter
        presenter.searchText = "banana"
        #expect(presenter.entries.map(\.recipe.name) == ["Smoothie"])
    }

    @Test("Test A Typo Finds A Recipe, And Quickest Keeps Its Order")
    func testATypoFindsARecipe() {
        let presenter = makeScreen([
            recipe("Porridge", prep: 20), recipe("Berry Porridge", prep: 5), recipe("Partridge", prep: 1)
        ]).presenter
        presenter.searchText = "porrigde"
        #expect(presenter.entries.map(\.recipe.name) == ["Berry Porridge", "Porridge"])
        presenter.searchText = "porridge"
        // Two letters away, so it comes last. In a list with an order of its own it would mix in, so there it stays out.
        #expect(presenter.entries.map(\.recipe.name) == ["Porridge", "Berry Porridge", "Partridge"])
        presenter.filter = .quickest
        #expect(presenter.entries.map(\.recipe.name) == ["Berry Porridge", "Porridge"])
    }

    @Test("Test The Plus Logs One Serving")
    func testThePlusLogsOneServing() async throws {
        let screen = makeScreen([recipe("Porridge")])
        screen.presenter.onLogPressed(try #require(screen.presenter.entries.first))
        await TestManagers.eventually { !screen.presenter.isLogging }
        let item = try #require(screen.interactor.added.first?.items.last)
        #expect(item.amount == 1)
        // 200 g of oats between four.
        #expect(abs((item.calories ?? 0) - 194.5) < 0.001)
    }

    @Test("Test A Long Press Edits, Stars Or Deletes A Recipe")
    func testALongPress() async throws {
        let screen = makeScreen([recipe("Porridge")])
        let entry = try #require(screen.presenter.entries.first)
        let actions = screen.presenter.actions(for: entry)

        actions.onEdit?()
        #expect(screen.router.created.first?.editing?.id == entry.id)
        actions.onFavourite?()
        await TestManagers.eventually { screen.interactor.favourited == [entry.id: true] }
        actions.onDelete?()
        #expect(screen.router.alertTitles == ["Delete Recipe"])
        #expect(screen.interactor.deletedIds.isEmpty)
        await screen.presenter.delete(entry.recipe)
        #expect(screen.interactor.deletedIds == [entry.id])
    }

    @Test("Test Opening And Creating")
    func testOpeningAndCreating() {
        let screen = makeScreen([recipe("Porridge")])
        screen.presenter.onRecipePressed(recipe: recipe("Porridge"))
        screen.presenter.searchText = "Stew"
        screen.presenter.onCreatePressed()
        #expect(screen.router.details.first?.recipeTemplate.name == "Porridge")
        #expect(screen.router.created.first?.name == "Stew")
    }

    @Test("Test Appearing In The List Is Tracked As A Screen View")
    func testAppearingIsTracked() {
        let screen = makeScreen([])
        screen.presenter.onViewAppear()
        #expect(screen.presenter.isEmpty)
        #expect(screen.interactor.trackedScreenEventNames == ["RecipesView_Appear"])
    }
}
