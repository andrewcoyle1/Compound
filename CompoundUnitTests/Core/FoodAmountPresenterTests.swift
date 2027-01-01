//
//  FoodAmountPresenterTests.swift
//  CompoundUnitTests
//

import Testing
import Foundation
import SwiftUI
@testable import Compound

/// How much of a food or a recipe, before it is logged.
@MainActor
struct FoodAmountPresenterTests {

    private final class Interactor: SpyGlobalInteractor, FoodAmountInteractor {
        var currentUser: UserModel? = UserModel(userId: "user-1")
        var currentDietPlan: DietPlan?
        var userMeals: [MealLogModel] = []
        var foods: [FoodModel] = []
        var error: Error?
        private(set) var saved: [MealLogModel] = []
        private(set) var favouriteFoods: Set<String> = []
        private(set) var favouriteRecipes: Set<String> = []
        private(set) var deletedIds: [String] = []

        func getMeals(for dayKey: String) throws -> [MealLogModel] { userMeals.filter { $0.dayKey == dayKey } }

        func addMeal(_ meal: MealLogModel) async throws {
            if let error { throw error }
            saved.append(meal)
        }

        func isFavouriteFood(id: String) -> Bool { favouriteFoods.contains(id) }
        func isFavouriteRecipe(id: String) -> Bool { favouriteRecipes.contains(id) }

        func setFavouriteFood(id: String, isFavourite: Bool) async throws {
            if let error { throw error }
            if isFavourite { favouriteFoods.insert(id) } else { favouriteFoods.remove(id) }
        }

        func setFavouriteRecipe(id: String, isFavourite: Bool) async throws {
            if let error { throw error }
            if isFavourite { favouriteRecipes.insert(id) } else { favouriteRecipes.remove(id) }
        }

        func deleteFood(ingredientId: String) async throws {
            if let error { throw error }
            deletedIds.append(ingredientId)
        }
    }

    private final class Router: FoodAmountRouter {
        let router: AnyRouter = TestRouting.anyRouter
        private(set) var alertTitles: [String] = []
        private(set) var foodForms: [CreateFoodDelegate] = []
        private(set) var recipeForms: [CreateRecipeDelegate] = []

        func showCreateFoodView(delegate: CreateFoodDelegate) { foodForms.append(delegate) }
        func showCreateRecipeView(delegate: CreateRecipeDelegate) { recipeForms.append(delegate) }

        func showAlert(title: String, subtitle: String?, buttons: (@Sendable () -> AnyView)?) { alertTitles.append(title) }
        func showSimpleAlert(title: String, subtitle: String?) { alertTitles.append(title) }
        func showDevSettingsView() { }
    }

    private struct Screen {
        let presenter: FoodAmountPresenter
        let interactor: Interactor
        let router: Router
    }

    private func makeScreen(_ delegate: FoodAmountDelegate, meals: [MealLogModel] = [], foods: [FoodModel] = []) -> Screen {
        let interactor = Interactor()
        interactor.userMeals = meals
        interactor.foods = foods
        let router = Router()
        return Screen(
            presenter: FoodAmountPresenter(interactor: interactor, router: router, delegate: delegate),
            interactor: interactor,
            router: router
        )
    }

    /// 250 kcal per 100 g, a slice being 40 g.
    private let bread = FoodModel(
        ingredientId: "bread",
        authorId: "user-1",
        name: "Bread",
        nutrients: NutrientMap([.calories: 250]),
        servingWeight: 40,
        portionSize: 1,
        portionName: "slice"
    )

    /// 600 kcal in the pot, in four servings.
    private func chili(servings: Double = 4) -> RecipeTemplateModel {
        RecipeTemplateModel.newRecipeTemplate(
            name: "Chili",
            authorId: "user-1",
            ingredients: [
                RecipeIngredientModel(
                    ingredient: FoodModel(name: "Mince", nutrients: NutrientMap([.calories: 150])),
                    amount: 400,
                    unit: .grams
                )
            ],
            servingQuantity: servings
        )
    }

    private func meal(_ id: String, at date: Date, _ items: [MealItemModel]) -> MealLogModel {
        MealLogModel(mealId: id, authorId: "user-1", dayKey: date.dayKey, date: date, items: items)
    }

    private func today(at hour: Int) throws -> Date {
        try #require(Calendar.current.date(bySettingHour: hour, minute: 0, second: 0, of: .now))
    }

    // MARK: - What it opens at

    @Test("Test A Food Never Logged Opens At Its Portion")
    func testOpensAtPortion() {
        let screen = makeScreen(FoodAmountDelegate(pick: .food(bread)))
        #expect(screen.presenter.edit.value == 1)
        #expect(screen.presenter.item.unit == "slice")
        #expect(screen.presenter.item.resolvedGrams == 40)
        #expect(screen.presenter.item.calories == 100)
    }

    @Test("Test A Food Logged Before Opens As It Was Logged")
    func testOpensAsLogged() {
        let last = meal("a", at: .now.addingTimeInterval(-86_400), [bread.mealItem(amount: 120)])
        let screen = makeScreen(FoodAmountDelegate(pick: .food(bread)), meals: [last])
        #expect(screen.presenter.item.amount == 120)
        #expect(screen.presenter.item.unit == "g")
        #expect(screen.presenter.usual?.item.amount == 120)
    }

    @Test("Test A Food On The Plate Opens As It Is There")
    func testOpensAsOnThePlate() {
        let screen = makeScreen(FoodAmountDelegate(pick: .food(bread), plate: [bread.mealItem(amount: 75)], onPick: { _ in }))
        #expect(screen.presenter.item.amount == 75)
        // It takes the place of the one there, so that isn't counted as well.
        #expect(screen.presenter.dayLeft.before.calories == 0)
    }

    @Test("Test What Is Typed Becomes The Amount")
    func testTyping() {
        let screen = makeScreen(FoodAmountDelegate(pick: .food(bread)))
        screen.presenter.onFigurePressed()
        screen.presenter.typing?.press(.digit(3))
        screen.presenter.onTypedPressed()
        #expect(screen.presenter.item.amount == 3)
        #expect(screen.presenter.item.calories == 300)
        #expect(screen.presenter.typing == nil)
    }

    @Test("Test Nothing Can't Be Logged")
    func testNothing() {
        let screen = makeScreen(FoodAmountDelegate(pick: .food(bread)))
        screen.presenter.onAmountChanged { $0.show(0) }
        #expect(!screen.presenter.canLog)
        screen.presenter.onLogPressed()
        #expect(screen.interactor.saved.isEmpty)
    }

    // MARK: - A recipe

    @Test("Test A Recipe Is One Serving Of What It Makes")
    func testRecipeServing() {
        #expect(makeScreen(FoodAmountDelegate(pick: .recipe(chili()))).presenter.item.calories == 150)
        // One saved as making none counts as one serving.
        #expect(makeScreen(FoodAmountDelegate(pick: .recipe(chili(servings: 0)))).presenter.item.calories == 600)
    }

    @Test("Test All Of It Is Every Serving")
    func testAllOfIt() {
        let screen = makeScreen(FoodAmountDelegate(pick: .recipe(chili())))
        screen.presenter.onCountingPressed(.all)
        #expect(screen.presenter.item.amount == 4)
        #expect(screen.presenter.item.calories == 600)
        // Another amount is no longer all of it.
        screen.presenter.onAmountChanged { $0.show(3) }
        #expect(screen.presenter.counting == .servings)
    }

    @Test("Test A Plate Weighed Out Of The Pot Is Logged In Servings")
    func testPlateWeight() {
        let screen = makeScreen(FoodAmountDelegate(pick: .recipe(chili())))
        // The pot's weight comes first.
        screen.presenter.onCountingPressed(.plateWeight)
        #expect(screen.presenter.typingWhat == .pot)
        #expect(screen.presenter.counting == .servings)
        for digit in [1, 5, 2, 0] { screen.presenter.typing?.press(.digit(digit)) }
        screen.presenter.onTypedPressed()

        #expect(screen.presenter.counting == .plateWeight)
        #expect(screen.presenter.edit.shown == 380)
        screen.presenter.onAmountChanged { $0.show(570) }
        #expect(screen.presenter.item.amount == 1.5)
        #expect(screen.presenter.item.unit == "serving")
        #expect(screen.presenter.item.calories == 225)

        // Back in servings it is the same plate.
        screen.presenter.onCountingPressed(.servings)
        #expect(screen.presenter.edit.shown == 1.5)
    }

    // MARK: - Raw and cooked

    @Test("Test Cooked Is The Library's Other Food At The Same Weight")
    func testCooked() {
        let raw = FoodModel(ingredientId: "raw", name: "Chicken", description: "Skinless, raw", nutrients: NutrientMap([.calories: 120]))
        let cooked = FoodModel(ingredientId: "cooked", name: "Chicken", description: "Skinless, cooked", nutrients: NutrientMap([.calories: 165]))
        let screen = makeScreen(FoodAmountDelegate(pick: .food(raw)), foods: [raw, cooked, bread])
        #expect(screen.presenter.cookedState == .raw)
        screen.presenter.onAmountChanged { $0.show(200) }
        screen.presenter.onCookedStatePressed(.cooked)
        #expect(screen.presenter.cookedState == .cooked)
        #expect(screen.presenter.item.sourceId == "cooked")
        #expect(screen.presenter.item.amount == 200)
        #expect(screen.presenter.item.calories == 330)
    }

    @Test("Test Without The Other Food There Is No Choice")
    func testNoCounterpart() {
        let raw = FoodModel(ingredientId: "raw", name: "Chicken, raw")
        let other = FoodModel(ingredientId: "other", name: "Chicken thigh, cooked")
        #expect(CookedPair.counterpart(of: raw, in: [raw, other]) == nil)
        #expect(CookedPair.state(of: FoodModel(name: "Strawberries")) == nil)
    }

    // MARK: - Where it goes

    @Test("Test It Joins The Meal Of Its Hour")
    func testJoinsItsMeal() throws {
        let lunch = meal("lunch", at: try today(at: 12), [bread.mealItem(amount: 80)])
        let place = MealPlace(at: try today(at: 13), in: [lunch])
        let joined = place.meal(adding: bread.mealItem(amount: 40), authorId: "user-1")
        #expect(joined.mealId == "lunch")
        #expect(joined.date == lunch.date)
        #expect(joined.items.map(\.amount) == [80, 40])

        #expect(MealPlace(at: try today(at: 19), in: [lunch]).joining == nil)
    }

    @Test("Test A Snack Is A Meal Of Its Own")
    func testSnacksAreApart() throws {
        let snack = meal("snack", at: try today(at: 16), [bread.mealItem(amount: 80)])
        #expect(MealPlace(at: try today(at: 16), in: [snack]).joining == nil)
    }

    @Test("Test A Food By Itself Is Saved In Its Meal")
    func testLogsByItself() async throws {
        let screen = makeScreen(FoodAmountDelegate(pick: .food(bread)))
        screen.presenter.onTimeChanged(try today(at: 19))
        #expect(!screen.presenter.isForPlate)
        screen.presenter.onLogPressed()
        await TestManagers.eventually { screen.interactor.trackedEventNames.contains("FoodAmountView_Log_Success") }
        let saved = try #require(screen.interactor.saved.first)
        #expect(saved.date == (try today(at: 19)))
        #expect(saved.items.map(\.sourceId) == ["bread"])
    }

    @Test("Test A Save That Fails Says So")
    func testFailedSave() async {
        let screen = makeScreen(FoodAmountDelegate(pick: .food(bread)))
        screen.interactor.error = URLError(.cannotWriteToFile)
        screen.presenter.onLogPressed()
        await TestManagers.eventually { !screen.presenter.isSaving }
        #expect(screen.interactor.trackedEventNames.contains("FoodAmountView_Log_Fail"))
        #expect(screen.presenter.canLog)
    }

    /// A second Log after the plate failed to save doesn't put the food on it twice.
    @Test("Test Log Adds It To The Plate Once And Logs Each Time")
    func testLogsThePlate() {
        var added: [MealItemModel] = []
        var logged = 0
        let screen = makeScreen(FoodAmountDelegate(pick: .food(bread), onPick: { added.append($0) }, onLog: { logged += 1 }))
        screen.presenter.onLogPressed()
        screen.presenter.onLogPressed()
        #expect(added.map(\.amount) == [1])
        #expect(logged == 2)
        #expect(screen.interactor.saved.isEmpty)
    }

    @Test("Test The Rest Of The Plate Counts Toward The Day")
    func testPlateCounts() {
        let oats = FoodModel(ingredientId: "oats", name: "Oats", nutrients: NutrientMap([.calories: 380]))
        let screen = makeScreen(FoodAmountDelegate(pick: .food(bread), plate: [oats.mealItem(amount: 100)], onPick: { _ in }))
        #expect(screen.presenter.dayLeft.before.calories == 380)
        #expect(screen.presenter.dayLeft.adding.calories == 100)
    }

    // MARK: - Favorites and deleting

    @Test("Test The Star Is Written, And Goes Back If That Fails")
    func testFavourite() async {
        let screen = makeScreen(FoodAmountDelegate(pick: .food(bread)))
        screen.presenter.onFavouritePressed()
        #expect(screen.presenter.isFavourite)
        await TestManagers.eventually { screen.interactor.trackedEventNames.contains("FoodAmountView_Favourite_Success") }
        #expect(screen.interactor.favouriteFoods == [bread.id])

        screen.interactor.error = URLError(.networkConnectionLost)
        screen.presenter.onFavouritePressed()
        await TestManagers.eventually { screen.interactor.trackedEventNames.contains("FoodAmountView_Favourite_Fail") }
        #expect(screen.presenter.isFavourite)
    }

    @Test("Test An Edited Food Keeps Its Amount, Here And On The Plate")
    func testEditingAFood() throws {
        var picked: [MealItemModel] = []
        let onPlate = bread.mealItem(amount: 80)
        let screen = makeScreen(FoodAmountDelegate(pick: .food(bread), plate: [onPlate], onPick: { picked.append($0) }))
        #expect(screen.presenter.canEdit)
        screen.presenter.onEditPressed()
        let form = try #require(screen.router.foodForms.first)
        #expect(form.editing?.id == bread.id)

        var draft = CreateFoodDraft(editing: bread)
        draft.name = "Rye Bread"
        draft.energy = 200
        form.onSaved?(try #require(draft.food(authorId: "user-1")))
        #expect(screen.presenter.name == "Rye Bread")
        #expect(screen.presenter.item.amount == 80)
        #expect(abs((screen.presenter.item.calories ?? 0) - 160) < 0.001)
        #expect(picked.map(\.amount) == [80])
        #expect(abs((picked.first?.calories ?? 0) - 160) < 0.001)
    }

    @Test("Test Only One's Own Can Be Edited")
    func testOnlyOnesOwnCanBeEdited() {
        let shared = FoodModel(ingredientId: "shared", authorId: "someone-else", name: "Oats")
        #expect(!makeScreen(FoodAmountDelegate(pick: .food(shared))).presenter.canEdit)
        let screen = makeScreen(FoodAmountDelegate(pick: .recipe(chili())))
        #expect(screen.presenter.canEdit)
        screen.presenter.onEditPressed()
        screen.router.recipeForms.first?.onSaved?(chili(servings: 2))
        #expect(screen.presenter.item.amount == 1)
        #expect(screen.presenter.item.calories == 300)
    }

    @Test("Test Only One's Own Food Can Be Deleted, And It Asks First")
    func testDeleteAsks() {
        let screen = makeScreen(FoodAmountDelegate(pick: .food(bread)))
        #expect(screen.presenter.canDelete)
        screen.presenter.onDeletePressed()
        #expect(screen.router.alertTitles == ["Delete Food"])
        #expect(screen.interactor.deletedIds.isEmpty)

        let shared = FoodModel(ingredientId: "shared", authorId: "someone-else", name: "Oats")
        #expect(!makeScreen(FoodAmountDelegate(pick: .food(shared))).presenter.canDelete)
        #expect(!makeScreen(FoodAmountDelegate(pick: .recipe(chili()))).presenter.canDelete)
    }

    @Test("Test Deleting Leaves, And A Failure Stays")
    func testDelete() async {
        let screen = makeScreen(FoodAmountDelegate(pick: .food(bread)))
        var left = 0
        await screen.presenter.delete(bread) { left += 1 }
        #expect(screen.interactor.deletedIds == [bread.id])
        #expect(left == 1)

        screen.interactor.error = URLError(.networkConnectionLost)
        await screen.presenter.delete(bread) { left += 1 }
        #expect(left == 1)
        #expect(!screen.presenter.isDeleting)
        #expect(screen.router.alertTitles == ["Failed to delete food"])
    }
}
