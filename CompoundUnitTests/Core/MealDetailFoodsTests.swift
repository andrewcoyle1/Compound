//
//  MealDetailFoodsTests.swift
//  CompoundUnitTests
//

import Testing
import Foundation
@testable import Compound

/// One food moved, the meal made into a recipe, and a food's figures put right.
extension MealDetailPresenterTests {

    private var eaten: Date { Date(timeIntervalSince1970: 1_000_000) }

    private func food(_ name: String, author: String? = "user-1", calories: Double) -> FoodModel {
        FoodModel(
            ingredientId: "food-\(name)",
            authorId: author,
            name: name,
            nutrients: [.calories: calories, .protein: 21, .fiber: 2]
        )
    }

    private func addSnack(to screen: Screen) {
        screen.interactor.userMeals.append(MealLogModel(
            mealId: "snack",
            authorId: "user-1",
            dayKey: "2026-09-21",
            date: eaten.addingTimeInterval(3_600),
            items: [item("Yogurt", calories: 150)]
        ))
    }

    // MARK: - Move

    @Test("Test A Food Moves To Another Meal")
    func testAFoodMoves() async throws {
        let screen = makeScreen()
        addSnack(to: screen)
        try open("Rice", on: screen.presenter)
        screen.presenter.onMovePressed()
        #expect(screen.presenter.move?.place == .meal("snack"))

        screen.presenter.onMoveConfirmed()
        await TestManagers.eventually { screen.interactor.saved.count == 2 && !screen.presenter.isSaving }

        // Into the one first, so that a failure can't lose it.
        #expect(screen.interactor.saved.map(\.mealId) == ["snack", "meal-1"])
        #expect(screen.interactor.saved.first?.items.map(\.displayName) == ["Yogurt", "Rice"])
        #expect(screen.presenter.logged.items.map(\.displayName) == ["Chicken"])
        #expect(screen.presenter.moment == .meal)
    }

    /// What else is waiting for Save still is.
    @Test("Test Moving A Food Leaves Other Changes Waiting")
    func testMovingLeavesOtherChanges() async throws {
        let screen = makeScreen()
        addSnack(to: screen)
        try open("Chicken", on: screen.presenter)
        screen.presenter.onAmountChanged { $0.show(250) }
        try open("Rice", on: screen.presenter)
        screen.presenter.onMovePressed()

        screen.presenter.onMoveConfirmed()
        await TestManagers.eventually { screen.interactor.saved.count == 2 && !screen.presenter.isSaving }

        #expect(screen.presenter.logged.items.map(\.amount) == [100])
        #expect(screen.presenter.changeCount == 1)
    }

    @Test("Test The Last Food Takes The Meal Along")
    func testTheLastFoodTakesTheMeal() async throws {
        let screen = makeScreen(items: [item("Rice", calories: 200)])
        addSnack(to: screen)
        try open("Rice", on: screen.presenter)
        screen.presenter.onMovePressed()

        screen.presenter.onMoveConfirmed()
        await TestManagers.eventually { !screen.interactor.deletedMealIds.isEmpty }

        #expect(screen.interactor.deletedMealIds == ["meal-1"])
        #expect(screen.interactor.saved.map(\.mealId) == ["snack"])
    }

    @Test("Test Another Day Is Another Meal")
    func testAnotherDay() throws {
        let meal = MealLogModel(mealId: "a", authorId: "user-1", dayKey: eaten.dayKey, date: eaten, items: [item("Rice", calories: 200)])
        var move = FoodMove(item: meal.items[0], source: meal)
        #expect(move.target(in: [meal], now: eaten) == nil)

        let dayBefore = eaten.addingTimeInterval(-86_400)
        move.place = .otherDay(dayBefore)
        let target = try #require(move.target(in: [meal], now: eaten))

        #expect(target.dayKey == dayBefore.dayKey)
        #expect(target.mealId != "a")
        #expect(!move.keepsDay(target))
    }

    // MARK: - Recipe

    @Test("Test A Meal Becomes A Recipe And Stays As It Is")
    func testAMealBecomesARecipe() async throws {
        let screen = makeScreen()
        screen.presenter.onMakeRecipePressed()
        screen.presenter.recipe?.name = " Lunch Bowl "
        screen.presenter.onServingsPressed(1)

        screen.presenter.onSaveRecipePressed()
        await TestManagers.eventually { !screen.interactor.savedRecipes.isEmpty }

        let recipe = try #require(screen.interactor.savedRecipes.first)
        #expect(recipe.name == "Lunch Bowl")
        #expect(recipe.servingQuantity == 2)
        #expect(recipe.ingredients.map(\.amount) == [100, 100])
        #expect(NutritionScaling.perServing(recipe)[.calories] == 250)
        #expect(screen.interactor.saved.isEmpty)
    }

    /// Whatever a food was counted in, the recipe comes to what the meal did.
    @Test("Test A Recipe Keeps The Figures Of What Has No Weight")
    func testARecipeKeepsTheFigures() throws {
        let quick = MealItemModel(
            itemId: "quick",
            sourceType: .quickAdd,
            sourceId: "",
            displayName: "Quick Add",
            amount: 2,
            unit: "serving",
            nutrients: [.calories: 300]
        )
        let draft = RecipeDraft(items: [quick, item("Rice", calories: 200, amount: 50)], foods: [], recipes: [])

        let total = try #require(NutritionScaling.nutrients(of: draft.recipe(authorId: "user-1"))[.calories])

        #expect(abs(total - 500) < 0.001)
    }

    @Test("Test The Same Food Twice Is One Ingredient")
    func testTheSameFoodTwice() {
        let draft = RecipeDraft(items: [item("Rice", calories: 200), item("Rice", calories: 100, amount: 50)], foods: [], recipes: [])
        #expect(draft.ingredients.map(\.amount) == [150])
    }

    // MARK: - Figures

    @Test("Test Figures Put Right Reach The Food And This Meal")
    func testFiguresPutRight() async throws {
        let screen = makeScreen()
        screen.interactor.currentUser = UserModel(userId: "user-1")
        screen.interactor.foods = [food("Chicken", calories: 300)]
        try open("Chicken", on: screen.presenter)
        screen.presenter.onAmountChanged { $0.show(200) }
        screen.presenter.onFixFiguresPressed()
        screen.presenter.onFigureTilePressed(.protein)
        screen.presenter.figures?.type(KeypadEntry(31, fractionDigits: 1))

        screen.presenter.onSaveFiguresPressed()
        await TestManagers.eventually { !screen.interactor.saved.isEmpty && !screen.presenter.isSaving }

        let saved = try #require(screen.interactor.savedFoods.first)
        #expect(saved.protein == 31)
        #expect(saved.calories == 300)
        #expect(saved.fiber == 2)
        #expect(screen.presenter.logged.items.last?.proteinGrams == 31)
        // The amount that waits for Save has them too, and still waits.
        #expect(screen.presenter.meal.items.last?.proteinGrams == 62)
        #expect(screen.presenter.changeCount == 1)
    }

    @Test("Test From Now On Leaves The Meal Alone")
    func testFromNowOn() async throws {
        let screen = makeScreen()
        screen.interactor.currentUser = UserModel(userId: "user-1")
        screen.interactor.foods = [food("Chicken", calories: 300)]
        try open("Chicken", on: screen.presenter)
        screen.presenter.onFixFiguresPressed()
        screen.presenter.onFigureTilePressed(.calories)
        screen.presenter.figures?.type(KeypadEntry(165, fractionDigits: 0))
        screen.presenter.onReachPressed(.fromNowOn)

        screen.presenter.onSaveFiguresPressed()
        await TestManagers.eventually { !screen.interactor.savedFoods.isEmpty && !screen.presenter.isSaving }

        #expect(screen.interactor.savedFoods.first?.calories == 165)
        #expect(screen.interactor.saved.isEmpty)
    }

    /// A built-in food isn't the user's to change for every meal, so only this one is put right.
    @Test("Test Someone Elses Food Is Never Saved")
    func testSomeoneElsesFood() async throws {
        let screen = makeScreen()
        screen.interactor.currentUser = UserModel(userId: "user-1")
        screen.interactor.foods = [food("Chicken", author: nil, calories: 300)]
        try open("Chicken", on: screen.presenter)
        screen.presenter.onFixFiguresPressed()
        screen.presenter.onFigureTilePressed(.calories)
        screen.presenter.figures?.type(KeypadEntry(165, fractionDigits: 0))

        screen.presenter.onSaveFiguresPressed()
        await TestManagers.eventually { !screen.interactor.saved.isEmpty }

        #expect(screen.interactor.savedFoods.isEmpty)
        #expect(screen.interactor.saved.first?.items.last?.calories == 165)
    }

    /// A quick add has no food and no weight, so its figures are of one serving.
    @Test("Test A Quick Adds Figures Are Put Right In The Meal")
    func testQuickAddFigures() async throws {
        let quick = MealItemModel(
            itemId: "quick", sourceType: .quickAdd, sourceId: "", displayName: "Lunch",
            amount: 2, unit: "serving", nutrients: [.calories: 1_300, .protein: 40]
        )
        let screen = makeScreen(items: [quick])
        try open("quick", on: screen.presenter)
        #expect(screen.presenter.canFixFigures)
        screen.presenter.onFixFiguresPressed()
        #expect(screen.presenter.figures?.value(of: .calories) == 650)
        #expect(screen.presenter.figures?.hasLabel == false)
        screen.presenter.onFigureTilePressed(.calories)
        screen.presenter.figures?.type(KeypadEntry(560, fractionDigits: 0))

        screen.presenter.onSaveFiguresPressed()
        await TestManagers.eventually { !screen.interactor.saved.isEmpty && !screen.presenter.isSaving }

        let saved = try #require(screen.interactor.saved.first?.items.first)
        #expect(saved.calories == 1_120)
        #expect(saved.proteinGrams == 40)
        #expect(saved.amount == 2)
        #expect(screen.interactor.savedFoods.isEmpty)
    }

    // MARK: - Edit

    @Test("Test Edit Opens The First Food That Is Still There")
    func testEditOpensTheFirstFood() throws {
        let screen = makeScreen()
        try open("Rice", on: screen.presenter)
        screen.presenter.onTakeOffPressed()

        screen.presenter.onEditPressed()

        #expect(screen.presenter.moment == .food("Chicken"))
        screen.presenter.onTakeOffPressed()
        #expect(!screen.presenter.canEdit)
    }

    @Test("Test Add Food Stays Once Something Has Changed")
    func testAddFoodStays() throws {
        let screen = makeScreen()
        // It is the main button itself.
        #expect(!screen.presenter.offersAddFoodBesideMain)
        try open("Rice", on: screen.presenter)
        #expect(screen.presenter.offersAddFoodBesideMain)
        screen.presenter.onAmountChanged { $0.show(150) }
        screen.presenter.onMealPressed()
        #expect(screen.presenter.hasChanges)
        #expect(screen.presenter.offersAddFoodBesideMain)

        screen.presenter.onPartPressed()
        #expect(!screen.presenter.offersAddFoodBesideMain)
    }

    @Test("Test Typing The Same Figure Is No Change")
    func testTheSameFigureIsNoChange() throws {
        var figures = try #require(FoodFigures(item: item("Rice", calories: 200), foods: [], userId: nil))
        figures.open(.calories)
        figures.type(KeypadEntry(165, fractionDigits: 0))
        #expect(figures.hasChanges)
        figures.type(KeypadEntry(200, fractionDigits: 0))
        #expect(!figures.hasChanges)
    }

    @Test("Test A Label Fills In Every Figure It Has")
    func testLabelFillsIn() throws {
        var figures = try #require(FoodFigures(item: item("Rice", calories: 200), foods: [], userId: nil))
        let label = FoodModel(name: "Label", nutrients: [.calories: 350, .protein: 8, .sodiumMg: 12])

        figures.read(label)

        #expect(figures.value(of: .calories) == 350)
        #expect(figures.value(of: .protein) == 8)
        #expect(figures.value(of: .sodiumMg) == 12)
        #expect(figures.fromLabel == 3)
    }

    /// One sheet has to be away before the camera's can open, and the figures come back after it.
    @Test("Test The Camera Waits For The Sheet To Go")
    func testCameraWaits() {
        let screen = makeScreen()
        screen.presenter.sheet = .figures

        screen.presenter.onReadLabelPressed()
        #expect(screen.presenter.sheet == nil)
        #expect(screen.presenter.scan == nil)
        screen.presenter.onSheetDismissed()
        #expect(screen.presenter.scan?.onLabelRead != nil)
        screen.presenter.scan?.onClose?()

        #expect(screen.presenter.sheet == .figures)
        screen.presenter.onSheetDismissed()
        #expect(screen.presenter.scan == nil)
    }

    // MARK: - Deleting

    /// Opened from Nutrition, which offers to put it back, there is nothing to ask.
    @Test("Test Deleting Tells The Screen That Can Put It Back")
    func testDeletingTells() async {
        var gone: [String] = []
        let screen = makeScreen { gone.append($0.mealId) }

        screen.presenter.onDeletePressed()
        await TestManagers.eventually { !gone.isEmpty }

        #expect(gone == ["meal-1"])
        #expect(screen.interactor.deletedMealIds == ["meal-1"])
    }
}
