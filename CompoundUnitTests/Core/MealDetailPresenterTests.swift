//
//  MealDetailPresenterTests.swift
//  CompoundUnitTests
//

import Testing
import Foundation
@testable import Compound

/// A logged meal, which nothing changes until Save.
@MainActor
struct MealDetailPresenterTests {

    final class Interactor: SpyGlobalInteractor, MealDetailInteractor {
        var currentUser: UserModel?
        var currentDietPlan: DietPlan?
        var userMeals: [MealLogModel] = []
        var foods: [FoodModel] = []
        var saveError: Error?
        private(set) var saved: [MealLogModel] = []
        private(set) var deletedMealIds: [String] = []
        var userRecipeTemplates: [RecipeTemplateModel] = []
        private(set) var savedFoods: [FoodModel] = []
        private(set) var savedRecipes: [RecipeTemplateModel] = []
        private(set) var favourites: Set<String> = []

        func saveFood(_ ingredient: FoodModel) async throws { savedFoods.append(ingredient) }
        func saveExternalFood(_ food: FoodModel) async { savedFoods.append(food) }
        func saveRecipeTemplate(_ recipe: RecipeTemplateModel) async throws { savedRecipes.append(recipe) }
        func isFavouriteFood(id: String) -> Bool { favourites.contains(id) }
        func isFavouriteRecipe(id: String) -> Bool { favourites.contains(id) }
        func setFavouriteRecipe(id: String, isFavourite: Bool) async throws { }
        func setFavouriteFood(id: String, isFavourite: Bool) async throws {
            if isFavourite { favourites.insert(id) } else { favourites.remove(id) }
        }

        func getMeals(for dayKey: String) throws -> [MealLogModel] {
            userMeals.filter { $0.dayKey == dayKey }
        }

        func addMeal(_ meal: MealLogModel) async throws {
            if let saveError { throw saveError }
            saved.append(meal)
            userMeals.removeAll { $0.mealId == meal.mealId }
            userMeals.append(meal)
        }

        func deleteMealAndSync(id: String, dayKey: String, authorId: String) async throws {
            deletedMealIds.append(id)
        }
    }

    final class Router: MealDetailRouter {
        let router: AnyRouter = TestRouting.anyRouter
        private(set) var loggers: [AddMealDelegate] = []
        private(set) var unsavedCounts: [Int] = []

        func showAddMealView(delegate: AddMealDelegate) {
            loggers.append(delegate)
        }

        func showUnsavedChanges(count: Int, onSave: @escaping @Sendable () -> Void, onDiscard: @escaping @Sendable () -> Void) {
            unsavedCounts.append(count)
        }

        // Declared unguarded: the test target builds without -DDEV, so matching the protocol's
        // `#if` here would leave the conformance short of a requirement the app module compiled.
        func showDevSettingsView() { }
    }

    struct Screen {
        let presenter: MealDetailPresenter
        let interactor: Interactor
        let router: Router
    }

    func item(_ name: String, calories: Double, amount: Double = 100) -> MealItemModel {
        MealItemModel(
            itemId: name,
            sourceType: .ingredient,
            sourceId: "food-\(name)",
            displayName: name,
            amount: amount,
            unit: "g",
            resolvedGrams: amount,
            nutrients: NutrientMap([.calories: calories])
        )
    }

    func makeScreen(items: [MealItemModel]? = nil, onDeleted: ((MealLogModel) -> Void)? = nil) -> Screen {
        let interactor = Interactor()
        let router = Router()
        let meal = MealLogModel(
            mealId: "meal-1",
            authorId: "user-1",
            dayKey: "2026-09-21",
            date: Date(timeIntervalSince1970: 1_000_000),
            items: items ?? [item("Rice", calories: 200), item("Chicken", calories: 300)]
        )
        interactor.userMeals = [meal]
        return Screen(
            presenter: MealDetailPresenter(interactor: interactor, router: router, delegate: MealDetailDelegate(meal: meal, onDeleted: onDeleted)),
            interactor: interactor,
            router: router
        )
    }

    func open(_ name: String, on presenter: MealDetailPresenter) throws {
        presenter.onFoodPressed(try #require(presenter.foods.first { $0.id == name }))
    }

    @Test("Test Appearing Is Tracked")
    func testAppearingIsTracked() {
        let screen = makeScreen()
        screen.presenter.onViewAppear()
        #expect(screen.interactor.trackedScreenEventNames == ["MealDetailView_Appear"])
    }

    @Test("Test An Amount Waits For Save")
    func testAnAmountWaitsForSave() async throws {
        let screen = makeScreen()
        let presenter = screen.presenter
        try open("Chicken", on: presenter)

        presenter.onAmountChanged { $0.show(250) }

        #expect(presenter.meal.totalCalories == 950)
        #expect(presenter.changeCount == 1)
        #expect(presenter.logged.totalCalories == 500)
        #expect(screen.interactor.saved.isEmpty)

        presenter.onSavePressed()
        await TestManagers.eventually { !screen.interactor.saved.isEmpty && !presenter.hasChanges }

        #expect(screen.interactor.saved.first?.mealId == "meal-1")
        #expect(presenter.logged.items.map(\.amount) == [100, 250])
        #expect(presenter.moment == .meal)
    }

    /// A touch of the ruler by accident is one tap to take back.
    @Test("Test An Amount Can Be Put Back")
    func testAnAmountCanBePutBack() throws {
        let presenter = makeScreen().presenter
        try open("Chicken", on: presenter)
        presenter.onAmountChanged { $0.show(105) }
        #expect(presenter.canUndoAmount)

        presenter.onUndoAmountPressed()

        #expect(!presenter.hasChanges)
        #expect(presenter.edit?.value == 100)
    }

    @Test("Test Going Back To The Logged Amount Is No Change")
    func testTheLoggedAmountIsNoChange() throws {
        let presenter = makeScreen().presenter
        try open("Chicken", on: presenter)
        presenter.onAmountChanged { $0.show(105) }
        presenter.onAmountChanged { $0.show(100) }
        #expect(!presenter.hasChanges)
    }

    @Test("Test Nothing Is Never Saved As An Amount")
    func testNothingIsNeverAnAmount() throws {
        let presenter = makeScreen().presenter
        try open("Chicken", on: presenter)

        presenter.onAmountChanged { $0.show(0) }

        #expect(presenter.isAtZero)
        #expect(presenter.meal.items.map(\.amount) == [100, 100])

        presenter.onTakeOffPressed()

        #expect(presenter.meal.items.map(\.displayName) == ["Rice"])
        #expect(presenter.moment == .meal)
    }

    @Test("Test A Food Taken Off Can Be Put Back")
    func testAFoodCanBePutBack() throws {
        let presenter = makeScreen().presenter
        try open("Chicken", on: presenter)
        presenter.onTakeOffPressed()
        #expect(presenter.changeCount == 1)

        // Its dashed tile puts it back, and opens nothing.
        try open("Chicken", on: presenter)

        #expect(!presenter.hasChanges)
        #expect(presenter.moment == .meal)
    }

    /// An empty meal is not a thing to keep, so the last food asks before it takes the meal along.
    @Test("Test An Empty Meal Is Never Saved")
    func testAnEmptyMealIsNeverSaved() throws {
        let screen = makeScreen(items: [item("Rice", calories: 200)])
        try open("Rice", on: screen.presenter)
        screen.presenter.onTakeOffPressed()

        screen.presenter.onSavePressed()

        #expect(!screen.interactor.trackedEventNames.contains("MealDetailView_SaveMeal_Start"))
        #expect(!screen.presenter.isSaving)
    }

    @Test("Test A Failed Save Keeps The Changes")
    func testAFailedSaveKeepsTheChanges() async throws {
        let screen = makeScreen()
        screen.interactor.saveError = URLError(.unknown)
        try open("Chicken", on: screen.presenter)
        screen.presenter.onAmountChanged { $0.show(250) }

        screen.presenter.onSavePressed()
        await TestManagers.eventually { screen.interactor.trackedEventNames.contains("MealDetailView_SaveMeal_Fail") }

        #expect(screen.presenter.changeCount == 1)
    }

    @Test("Test Leaving With Changes Asks")
    func testLeavingWithChangesAsks() throws {
        let screen = makeScreen()
        screen.presenter.onBackPressed()
        #expect(screen.router.unsavedCounts.isEmpty)

        try open("Chicken", on: screen.presenter)
        screen.presenter.onAmountChanged { $0.show(250) }
        screen.presenter.onBackPressed()

        #expect(screen.router.unsavedCounts == [1])
    }

    @Test("Test Added Food Waits For Save And Leaves The Draft Alone")
    func testAddedFoodWaitsForSave() throws {
        let screen = makeScreen()
        screen.presenter.onAddFoodPressed()
        let logger = try #require(screen.router.loggers.first)
        #expect(logger.mealLog.items.isEmpty)

        logger.onPicked?([item("Oil", calories: 90, amount: 10)])

        #expect(screen.presenter.meal.totalCalories == 590)
        #expect(screen.presenter.changeCount == 1)
        #expect(screen.interactor.saved.isEmpty)
    }

    @Test("Test An AI's New Food Joins The Library With The Meal, And Not Before")
    func testAnEstimatedFoodIsSaved() async throws {
        let screen = makeScreen()
        screen.presenter.onAddFoodPressed()
        screen.router.loggers.first?.onPicked?([item("Oil", calories: 90, amount: 10).marked(asEstimate: true)])
        #expect(screen.interactor.savedFoods.isEmpty)

        screen.presenter.onSavePressed()
        #expect(await TestManagers.eventually { screen.interactor.savedFoods.map(\.name) == ["Oil"] })
        #expect(screen.interactor.savedFoods.first?.nutrients[.calories] == 900)
    }

    @Test("Test Putting An Estimate's Figures Right Takes Its Mark Off")
    func testFiguresPutRight() throws {
        let guess = item("Oil", calories: 90, amount: 10).marked(asEstimate: true)
        var figures = try #require(FoodFigures(item: guess, foods: [], userId: "user-1"))
        figures.open(.calories)
        figures.type(KeypadEntry(880, fractionDigits: 0))
        #expect(figures.fixed(guess).isEstimate == nil)
        // Another amount of a food that isn't in the library still has the AI's figures.
        var edit = AmountEdit(item: guess, food: nil, usual: nil)
        edit.show(20)
        #expect(edit.item.isEstimate == true)
    }

    @Test("Test Part Of It Is Saved, But For What Was Finished")
    func testPartOfIt() async {
        let screen = makeScreen()
        screen.presenter.onPartPressed()
        screen.presenter.onPartFoodPressed("Rice")
        #expect(screen.presenter.shown.totalCalories == 350)

        screen.presenter.onSavePartPressed()
        await TestManagers.eventually { !screen.interactor.saved.isEmpty }

        #expect(screen.interactor.saved.first?.items.map(\.amount) == [100, 50])
    }

    @Test("Test Logging It Again Is Another Meal")
    func testLoggingItAgain() async throws {
        let screen = makeScreen()
        screen.presenter.onLogAgainPressed()
        screen.presenter.again.portion = .half

        screen.presenter.onLogAgainConfirmed()
        await TestManagers.eventually { !screen.interactor.saved.isEmpty }

        let copy = try #require(screen.interactor.saved.first)
        #expect(copy.mealId != "meal-1")
        #expect(copy.totalCalories == 250)
        #expect(Set(copy.items.map(\.itemId)).isDisjoint(with: ["Rice", "Chicken"]))
        #expect(screen.presenter.logged.totalCalories == 500)
    }
}
