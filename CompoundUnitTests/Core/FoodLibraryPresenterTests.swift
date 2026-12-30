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

/// The library tab: recipes, foods, and the favourites of both.
@MainActor
struct FoodLibraryPresenterTests {

    private final class Interactor: SpyGlobalInteractor, FoodLibraryInteractor {
        var foods: [FoodModel] = []
        var userRecipeTemplates: [RecipeTemplateModel] = []
        var foodLogSettings: FoodLogSettings = FoodLogSettings(authorId: "user-1")
        var userMeals: [MealLogModel] = []
    }

    private final class Router: FoodLibraryRouter {
        let router: AnyRouter = TestRouting.anyRouter
        private(set) var amountDelegates: [FoodAmountDelegate] = []
        private(set) var recipeDetailDelegates: [RecipeDetailDelegate] = []

        func showFoodAmountView(delegate: FoodAmountDelegate) {
            amountDelegates.append(delegate)
        }

        func showRecipeDetailView(delegate: RecipeDetailDelegate) {
            recipeDetailDelegates.append(delegate)
        }
    }

    private struct Screen {
        let presenter: FoodLibraryPresenter
        let interactor: Interactor
        let router: Router
    }

    private func makeScreen(quickAdd: Bool = false, favouriteFoodIds: [String] = []) -> Screen {
        let interactor = Interactor()
        interactor.foodLogSettings.quickAddEnabled = quickAdd
        interactor.foodLogSettings.favouriteFoodIds = favouriteFoodIds
        let router = Router()
        return Screen(
            presenter: FoodLibraryPresenter(interactor: interactor, router: router),
            interactor: interactor,
            router: router
        )
    }

    private func food(_ name: String) -> FoodModel {
        FoodModel(ingredientId: name, name: name)
    }

    private func recipe(_ name: String) -> RecipeTemplateModel {
        RecipeTemplateModel.newRecipeTemplate(name: name, authorId: "user-1")
    }

    // MARK: - Tabs

    /// Favourites are what gets logged again and again, so the library opens on them once there
    /// are any, and on Recipes until then.
    @Test("Test The Library Opens On Favourites When There Are Any")
    func testTheLibraryOpensOnFavouritesWhenThereAreAny() {
        #expect(makeScreen().presenter.foodLibraryOption == .recipes)
        #expect(makeScreen(favouriteFoodIds: ["Oats"]).presenter.foodLibraryOption == .favourites)
    }

    @Test("Test Changing Tab Clears The Search And Plays A Selection Haptic")
    func testChangingTabClearsTheSearchAndPlaysASelectionHaptic() {
        let screen = makeScreen()
        screen.presenter.searchText = "oat"

        screen.presenter.foodLibraryOption = .foods
        screen.presenter.onLibraryOptionChanged()

        #expect(screen.presenter.searchText.isEmpty)
        #expect(screen.interactor.playedHaptics.map { "\($0)" } == ["selection"])
    }

    // MARK: - Favourites

    @Test("Test Favourite Foods Are Resolved From Their Ids")
    func testFavouriteFoodsAreResolvedFromTheirIds() {
        let screen = makeScreen()
        screen.interactor.foods = [food("Oats"), food("Milk"), food("Honey")]
        screen.interactor.foodLogSettings.favouriteFoodIds = ["Oats", "Honey"]

        #expect(screen.presenter.favouriteFoods.map(\.name) == ["Honey", "Oats"])
    }

    /// A favourite whose food has since been deleted is dropped rather than drawn as a blank row
    /// the user cannot open or remove.
    @Test("Test A Favourite Whose Food Is Gone Is Dropped")
    func testAFavouriteWhoseFoodIsGoneIsDropped() {
        let screen = makeScreen()
        screen.interactor.foods = [food("Oats")]
        screen.interactor.foodLogSettings.favouriteFoodIds = ["Oats", "Deleted"]

        #expect(screen.presenter.favouriteFoods.map(\.name) == ["Oats"])
    }

    @Test("Test Favourites Are Sorted By Name")
    func testFavouritesAreSortedByName() {
        let screen = makeScreen()
        screen.interactor.foods = [food("Yoghurt"), food("Apples"), food("Milk")]
        screen.interactor.foodLogSettings.favouriteFoodIds = ["Yoghurt", "Apples", "Milk"]

        #expect(screen.presenter.favouriteFoods.map(\.name) == ["Apples", "Milk", "Yoghurt"])
    }

    /// The filter is a contains match and ignores case, which is what a user typing three letters
    /// into a filter box expects.
    @Test("Test The Filter Matches Part Of A Name Regardless Of Case")
    func testTheFilterMatchesPartOfANameRegardlessOfCase() {
        let screen = makeScreen()
        screen.interactor.foods = [food("Oat Milk"), food("Whole Milk"), food("Apples")]
        screen.interactor.foodLogSettings.favouriteFoodIds = ["Oat Milk", "Whole Milk", "Apples"]

        screen.presenter.searchText = "MILK"

        #expect(screen.presenter.favouriteFoods.map(\.name) == ["Oat Milk", "Whole Milk"])
    }

    @Test("Test An Empty Filter Shows Everything")
    func testAnEmptyFilterShowsEverything() {
        let screen = makeScreen()
        screen.interactor.foods = [food("Oats"), food("Milk")]
        screen.interactor.foodLogSettings.favouriteFoodIds = ["Oats", "Milk"]

        screen.presenter.searchText = "   "

        #expect(screen.presenter.favouriteFoods.count == 2)
    }

    @Test("Test Favourite Recipes Are Resolved And Filtered The Same Way")
    func testFavouriteRecipesAreResolvedAndFilteredTheSameWay() {
        let screen = makeScreen()
        let chilli = recipe("Chilli")
        let curry = recipe("Curry")
        screen.interactor.userRecipeTemplates = [chilli, curry]
        screen.interactor.foodLogSettings.favouriteRecipeIds = [chilli.id, curry.id]

        screen.presenter.searchText = "chil"

        #expect(screen.presenter.favouriteRecipes.map(\.name) == ["Chilli"])
    }

    @Test("Test Having No Favourites Is Reported")
    func testHavingNoFavouritesIsReported() {
        let screen = makeScreen()

        #expect(!screen.presenter.hasFavourites)

        screen.interactor.foodLogSettings.favouriteFoodIds = ["Oats"]
        #expect(screen.presenter.hasFavourites)
    }

    // MARK: - Opening a favourite

    private func delegate(onPick: ((MealItemModel) -> Void)? = nil, onLog: (() -> Void)? = nil) -> FoodLibraryDelegate {
        FoodLibraryDelegate(mealItems: .constant([]), onItemPick: onPick, onLog: onLog)
    }

    /// The default. A favourite goes through the amount step like anything else, because adding
    /// it at some assumed quantity would log a number the user never chose.
    @Test("Test A Favourite Food Opens The Amount Step")
    func testAFavouriteFoodOpensTheAmountStep() {
        let screen = makeScreen()
        #expect(screen.interactor.foodLogSettings.quickAddEnabled == false)

        var picked: [MealItemModel] = []
        screen.presenter.onFavouriteFoodPressed(food("Oats"), delegate: delegate(onPick: { picked.append($0) }))

        #expect(screen.router.amountDelegates.count == 1)
        #expect(screen.router.amountDelegates.first?.pick.foodKey == RecentPick.food(food("Oats")).foodKey)
        #expect(picked.isEmpty)
    }

    /// Quick Add is the user asking for that assumed quantity: the food's own portion, logged
    /// without the amount step.
    @Test("Test Quick Add Logs A Favourite Without The Amount Step")
    func testQuickAddLogsAFavouriteWithoutTheAmountStep() throws {
        let screen = makeScreen(quickAdd: true)
        let oats = FoodModel(ingredientId: "oats", name: "Oats", servingWeight: 40)

        var picked: [MealItemModel] = []
        screen.presenter.onFavouriteFoodPressed(oats, delegate: delegate(onPick: { picked.append($0) }))

        #expect(screen.router.amountDelegates.isEmpty)
        let item = try #require(picked.first)
        #expect(item.displayName == "Oats")
        #expect(item.amount == 40)
    }

    /// Browsing, a favourite recipe opens its page.
    @Test("Test A Favourite Recipe Opens Its Detail")
    func testAFavouriteRecipeOpensItsDetail() {
        let screen = makeScreen()

        screen.presenter.onFavouriteRecipePressed(recipe("Chilli"), delegate: delegate())

        #expect(screen.router.recipeDetailDelegates.first?.recipeTemplate.name == "Chilli")
    }

    /// Logging, a favourite recipe goes to its servings with the plate's Log, like every other
    /// recipe row. It used to open the recipe's page, which cannot log it.
    @Test("Test A Favourite Recipe Picked While Logging Opens Its Servings")
    func testAFavouriteRecipePickedWhileLoggingOpensItsServings() {
        let screen = makeScreen()
        var logged = 0

        let chilli = recipe("Chilli")
        screen.presenter.onFavouriteRecipePressed(chilli, delegate: delegate(onPick: { _ in }, onLog: { logged += 1 }))
        screen.router.amountDelegates.first?.onLog?()

        #expect(screen.router.recipeDetailDelegates.isEmpty)
        #expect(screen.router.amountDelegates.first?.pick.foodKey == RecentPick.recipe(chilli).foodKey)
        #expect(logged == 1)
    }

    @Test("Test The Search Prompt Follows The Tab")
    func testTheSearchPromptFollowsTheTab() {
        let screen = makeScreen()

        screen.presenter.foodLibraryOption = .recipes
        #expect(screen.presenter.searchPrompt == "Filter Recipes")

        screen.presenter.foodLibraryOption = .favourites
        #expect(screen.presenter.searchPrompt == "Filter Favorites")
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

        screen.presenter.onModePressed(.barcode)
        #expect(screen.presenter.mode == .barcode)

        screen.presenter.onModePressed(.quickAdd)
        #expect(screen.presenter.mode == .quickAdd)
    }

    /// Switching mode is a segment change, so it clicks; tapping the mode already shown does not.
    @Test("Test Switching Mode Plays A Selection Haptic Once")
    func testSwitchingModePlaysASelectionHapticOnce() {
        let screen = makeScreen()

        screen.presenter.onModePressed(.barcode)
        screen.presenter.onModePressed(.barcode)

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

    /// The logger takes a scanned food, and changes its amount once the scanner has gone.
    @Test("Test A Scanned Food Is Handed To The Plate")
    func testAScannedFoodIsHandedToThePlate() {
        let screen = makeScreen(mode: .barcode)
        var scanned: [String] = []
        let delegate = NutritionLibraryPickerDelegate(opensOn: .barcode, plate: { [] }, onPick: { _ in }, onFoodScanned: { scanned.append($0.name) })

        screen.presenter.onFoodScanned(FoodModel(ingredientId: "off-1", name: "Oat Milk"), delegate: delegate)

        #expect(scanned == ["Oat Milk"])
        #expect(screen.interactor.playedHaptics.map { "\($0)" } == ["success"])
    }
}

/// The foods list.
@MainActor
struct FoodsPresenterTests {

    private final class Interactor: SpyGlobalInteractor, FoodsInteractor { }

    /// `FoodsRouter` does not extend `GlobalRouter`, so this double needs only its two methods.
    private final class Router: FoodsRouter {
        private(set) var amountDelegates: [FoodAmountDelegate] = []

        func showFoodAmountView(delegate: FoodAmountDelegate) {
            amountDelegates.append(delegate)
        }

        func showSimpleAlert(title: String, subtitle: String?) { }
    }

    @Test("Test Pressing A Food Opens Its Amount")
    func testPressingAFoodOpensItsAmount() {
        let router = Router()
        let presenter = FoodsPresenter(interactor: Interactor(), router: router)

        presenter.onIngredientPressed(ingredient: FoodModel(ingredientId: "f1", name: "Oats"))

        #expect(router.amountDelegates.first?.pick.foodKey == "ingredient f1")
        #expect(router.amountDelegates.first?.onPick == nil)
    }
}
