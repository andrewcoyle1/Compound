//
//  FoodLibraryPresenterTests.swift
//  CompoundUnitTests
//
//  Created by Andrew Coyle on 21/09/2026.
//

import Testing
import Foundation
import SwiftUI
@testable import Compound

/// The meal logger's Library: foods, recipes, and the favourites of both.
@MainActor
struct FoodLibraryPresenterTests {

    private final class Interactor: SpyGlobalInteractor, FoodLibraryInteractor {
        var currentUser: UserModel? = UserModel(userId: "user-1")
        var foods: [FoodModel] = []
        var userRecipeTemplates: [RecipeTemplateModel] = []
        var foodLogSettings: FoodLogSettings = FoodLogSettings(authorId: "user-1")
        var userMeals: [MealLogModel] = []
    }

    private final class Router: FoodLibraryRouter {
        let router: AnyRouter = TestRouting.anyRouter
        private(set) var amountDelegates: [FoodAmountDelegate] = []
        private(set) var createdFoods: [CreateFoodDelegate] = []
        private(set) var createdRecipes: [CreateRecipeDelegate] = []

        func showFoodAmountView(delegate: FoodAmountDelegate) { amountDelegates.append(delegate) }
        func showCreateFoodView(delegate: CreateFoodDelegate) { createdFoods.append(delegate) }
        func showCreateRecipeView(delegate: CreateRecipeDelegate) { createdRecipes.append(delegate) }
    }

    /// The meal being filled.
    private final class Plate {
        var items: [MealItemModel] = []
        var logs = 0

        var delegate: FoodLibraryDelegate {
            FoodLibraryDelegate(
                plate: items,
                onPick: { self.items = Tray.put($0, on: self.items) },
                onTakeOff: { self.items = Tray.without(self.items, $0.foodKey) },
                onLog: { self.logs += 1 }
            )
        }
    }

    private struct Screen {
        let presenter: FoodLibraryPresenter
        let interactor: Interactor
        let router: Router
        let plate = Plate()

        @MainActor var names: [String] { presenter.entries(on: plate.items).map(\.name) }
    }

    private func makeScreen(
        foods: [FoodModel] = [],
        recipes: [RecipeTemplateModel] = [],
        favourites: [String] = [],
        meals: [MealLogModel] = []
    ) -> Screen {
        let interactor = Interactor()
        interactor.foods = foods
        interactor.userRecipeTemplates = recipes
        interactor.userMeals = meals
        interactor.foodLogSettings.favouriteFoodIds = favourites
        let router = Router()
        return Screen(presenter: FoodLibraryPresenter(interactor: interactor, router: router), interactor: interactor, router: router)
    }

    private func food(_ name: String, brand: String? = nil) -> FoodModel {
        FoodModel(ingredientId: name, name: name, brandName: brand, servingWeight: 40)
    }

    private func recipe(_ name: String) -> RecipeTemplateModel {
        RecipeTemplateModel.newRecipeTemplate(name: name, authorId: "user-1")
    }

    // MARK: - What it lists

    /// Favourites are what gets logged again and again, so the library opens on them once there are any.
    @Test("Test The Library Opens On Favourites When There Are Any")
    func testTheLibraryOpensOnFavouritesWhenThereAreAny() {
        #expect(makeScreen().presenter.option == .foods)
        #expect(makeScreen(favourites: ["Oats"]).presenter.option == .favourites)
    }

    @Test("Test Each Heading Lists Its Own, By Name")
    func testEachHeadingListsItsOwnByName() {
        let screen = makeScreen(foods: [food("Oats"), food("Milk")], recipes: [recipe("Chilli")], favourites: ["Oats"])
        screen.interactor.foodLogSettings.favouriteRecipeIds = screen.interactor.userRecipeTemplates.map(\.id)

        #expect(screen.names == ["Chilli", "Oats"])
        screen.presenter.option = .foods
        #expect(screen.names == ["Milk", "Oats"])
        screen.presenter.option = .recipes
        #expect(screen.names == ["Chilli"])
    }

    /// A favourite whose food has since been deleted is dropped rather than drawn as a blank plate.
    @Test("Test A Favourite Whose Food Is Gone Is Dropped")
    func testAFavouriteWhoseFoodIsGoneIsDropped() {
        #expect(makeScreen(foods: [food("Oats")], favourites: ["Oats", "Deleted"]).names == ["Oats"])
    }

    @Test("Test Foods With A Brand Stay Out When The Settings Leave Them Out")
    func testFoodsWithABrandStayOutWhenTheSettingsLeaveThemOut() {
        let screen = makeScreen(foods: [food("Oats"), food("Bar", brand: "Acme")])
        #expect(screen.names == ["Bar", "Oats"])

        screen.interactor.foodLogSettings.showBrandedFoods = false
        #expect(screen.names == ["Oats"])
    }

    @Test("Test The Search Matches Part Of A Name Regardless Of Case")
    func testTheSearchMatchesPartOfANameRegardlessOfCase() {
        let screen = makeScreen(foods: [food("Oat Milk"), food("Whole Milk"), food("Apples")])

        screen.presenter.searchText = "MILK"
        #expect(screen.names == ["Oat Milk", "Whole Milk"])
        screen.presenter.searchText = "   "
        #expect(screen.names.count == 3)
        screen.presenter.searchText = "bread"
        #expect(screen.names.isEmpty)
        #expect(!screen.presenter.isEmpty)
    }

    @Test("Test A Typo Finds The Food, And The Closest Match Comes First")
    func testATypoFindsTheFood() {
        let screen = makeScreen(foods: [food("Chicken Soup"), food("Roast Chicken"), food("Chicken"), food("Apples")])

        screen.presenter.searchText = "chikcen"
        #expect(screen.names == ["Chicken", "Chicken Soup", "Roast Chicken"])
        screen.presenter.searchText = "chicken"
        #expect(screen.names == ["Chicken", "Chicken Soup", "Roast Chicken"])
    }

    @Test("Test Changing Heading Clears The Search And Plays A Selection Haptic")
    func testChangingHeadingClearsTheSearchAndPlaysASelectionHaptic() {
        let screen = makeScreen()
        screen.presenter.searchText = "oat"

        screen.presenter.option = .recipes
        screen.presenter.onOptionChanged()

        #expect(screen.presenter.searchText.isEmpty)
        #expect(screen.interactor.playedHaptics.map { "\($0)" } == ["selection"])
    }

    // MARK: - The plate

    /// The + adds the amount last logged, and what takes its place takes the food off again.
    @Test("Test The Plus Puts A Food On The Plate And The Check Takes It Off")
    func testThePlusPutsAFoodOnThePlateAndTheCheckTakesItOff() throws {
        let oats = food("Oats")
        let before = MealLogModel(authorId: "user-1", dayKey: Date.now.dayKey, date: .now, items: [oats.mealItem(amount: 75)])
        let screen = makeScreen(foods: [oats], meals: [before])

        let entry = try #require(screen.presenter.entries(on: []).first)
        #expect(!entry.isOnPlate)
        screen.presenter.onTogglePressed(entry, delegate: screen.plate.delegate)
        #expect(screen.plate.items.map(\.amount) == [75])
        #expect(screen.plate.items.first?.id != before.items.first?.id)

        let added = try #require(screen.presenter.entries(on: screen.plate.items).first)
        #expect(added.isOnPlate)
        screen.presenter.onTogglePressed(added, delegate: screen.plate.delegate)
        #expect(screen.plate.items.isEmpty)
        #expect(screen.router.amountDelegates.isEmpty)
        #expect(screen.interactor.trackedEventNames == ["FoodLibraryView_Item_Selected"])
    }

    /// Its figures are for what is on the meal, not for what it was the last time.
    @Test("Test A Food On The Plate Shows The Amount It Has There")
    func testAFoodOnThePlateShowsTheAmountItHasThere() {
        let oats = food("Oats")
        let screen = makeScreen(foods: [oats])
        screen.plate.items = [oats.mealItem(amount: 120)]

        #expect(screen.presenter.entries(on: screen.plate.items).map(\.item.amount) == [120])
    }

    @Test("Test The Rest Of A Plate Opens Its Amount With The Meal's Log")
    func testTheRestOfAPlateOpensItsAmountWithTheMealsLog() throws {
        let chilli = recipe("Chilli")
        let screen = makeScreen(recipes: [chilli])
        screen.presenter.option = .recipes

        let entry = try #require(screen.presenter.entries(on: []).first)
        screen.presenter.onEntryPressed(entry, delegate: screen.plate.delegate)

        let amount = try #require(screen.router.amountDelegates.first)
        #expect(amount.pick.foodKey == RecentPick.recipe(chilli).foodKey)
        amount.onLog?()
        #expect(screen.plate.logs == 1)
        #expect(screen.plate.items.isEmpty)
    }

    /// One made while logging was made for this meal.
    @Test("Test What Is Made Here Goes On The Plate")
    func testWhatIsMadeHereGoesOnThePlate() {
        let screen = makeScreen()
        screen.presenter.searchText = " Rye Bread "

        screen.presenter.onCreateFoodPressed(delegate: screen.plate.delegate)
        #expect(screen.router.createdFoods.first?.name == "Rye Bread")
        screen.router.createdFoods.first?.onSaved?(food("Rye Bread"))
        screen.presenter.onCreateRecipePressed(delegate: screen.plate.delegate)
        screen.router.createdRecipes.first?.onSaved?(recipe("Stew"))

        #expect(screen.plate.items.map(\.displayName) == ["Rye Bread", "Stew"])
    }

    @Test("Test The Two Ways To Pick Are Told Apart")
    func testTheTwoWaysToPickAreToldApart() {
        let item = food("Oats").quickAddItem(lastLoggedIn: [])

        #expect(FoodLibraryPresenter.Event.itemSelected(item, method: "amount").parameters?["method"] as? String == "amount")
        #expect(FoodLibraryPresenter.Event.optionChanged(.recipes).parameters?["option"] as? String == "recipes")
    }

    @Test("Test An Edited Food On The Plate Keeps Its Amount")
    func testAnEditedFoodOnThePlate() throws {
        let oats = FoodModel(ingredientId: "oats", authorId: "user-1", name: "Oats", nutrients: [.calories: 380])
        let screen = makeScreen(foods: [oats, food("Milk")])
        screen.plate.items = [oats.mealItem(amount: 50)]
        let entries = screen.presenter.entries(on: screen.plate.items)
        let milk = try #require(entries.first { $0.name == "Milk" })
        let own = try #require(entries.first { $0.name == "Oats" })
        #expect(screen.presenter.actions(for: milk, delegate: screen.plate.delegate).onEdit == nil)

        screen.presenter.actions(for: own, delegate: screen.plate.delegate).onEdit?()
        var draft = CreateFoodDraft(editing: oats)
        draft.energy = 400
        screen.router.createdFoods.first?.onSaved?(try #require(draft.food(authorId: "user-1")))
        #expect(screen.plate.items.map(\.amount) == [50])
        #expect(screen.plate.items.first?.calories == 200)
    }
}

/// The picker that fronts every way of adding food, and the foods list behind it.
@MainActor
struct NutritionPickerPresenterTests {

    private final class PickerInteractor: SpyGlobalInteractor, NutritionLibraryPickerInteractor { }

    private final class PickerRouter: NutritionLibraryPickerRouter {
        let router: AnyRouter = TestRouting.anyRouter
    }

    private struct Screen {
        let presenter: NutritionLibraryPickerPresenter
        let interactor: PickerInteractor
    }

    private func makeScreen(mode: NutritionPickerMode = .library) -> Screen {
        let interactor = PickerInteractor()
        return Screen(
            presenter: NutritionLibraryPickerPresenter(interactor: interactor, router: PickerRouter(), mode: mode),
            interactor: interactor
        )
    }

    /// The logger's menu says which way of adding food it is for.
    @Test("Test The Picker Opens On What Was Asked For")
    func testThePickerOpensOnWhatWasAskedFor() {
        #expect(makeScreen(mode: .quickAdd).presenter.mode == .quickAdd)
    }

    @Test("Test Choosing A Mode Switches To It")
    func testChoosingAModeSwitchesToIt() {
        let screen = makeScreen()

        screen.presenter.onModePressed(.quickAdd)
        #expect(screen.presenter.mode == .quickAdd)

        screen.presenter.onModePressed(.library)
        #expect(screen.presenter.mode == .library)
    }

    /// Switching mode is a segment change, so it clicks; tapping the mode already shown does not.
    @Test("Test Switching Mode Plays A Selection Haptic Once")
    func testSwitchingModePlaysASelectionHapticOnce() {
        let screen = makeScreen()

        screen.presenter.onModePressed(.quickAdd)
        screen.presenter.onModePressed(.quickAdd)

        #expect(screen.interactor.playedHaptics.map { "\($0)" } == ["selection"])
    }

    /// The picker is the screen; its modes are tabs of it, logged as a tab change rather than
    /// as screen views of their own.
    @Test("Test The Picker Logs Its Screen And Each Tab Change")
    func testThePickerLogsItsScreenAndEachTabChange() {
        let screen = makeScreen()

        screen.presenter.onViewAppear()
        screen.presenter.onModePressed(.quickAdd)
        screen.presenter.onModePressed(.quickAdd)
        screen.presenter.onViewDisappear()

        #expect(screen.interactor.trackedScreenEventNames == ["NutritionLibraryPickerView_Appear"])
        #expect(screen.interactor.trackedEventNames == ["NutritionLibraryPickerView_Tab_Selected", "NutritionLibraryPickerView_Disappear"])
        #expect(NutritionLibraryPickerPresenter.Event.tabSelected(mode: .quickAdd).parameters?["tab"] as? String == "quickAdd")
    }

    @Test("Test Every Mode Has A Title And An Icon")
    func testEveryModeHasATitleAndAnIcon() {
        for mode in NutritionPickerMode.allCases {
            #expect(!mode.title.isEmpty)
            #expect(!mode.systemName.isEmpty)
        }
    }
}
