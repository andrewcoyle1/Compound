//
//  AmountPresenterTests.swift
//  CompoundUnitTests
//
//  Created by Andrew Coyle on 21/09/2026.
//

import Testing
import Foundation
import SwiftUI
@testable import Compound

/// Defining what one portion of a new food is.
///
/// The screen offers three mutually exclusive ways to describe a portion, and carries only the
/// fields belonging to the one chosen. Carrying a field from a branch the user did not pick would
/// define the food twice over, by weight and by serving at once.
@MainActor
struct PortionDefinitionPresenterTests {

    private final class Interactor: SpyGlobalInteractor, PortionDefinitionInteractor { }

    private final class Router: PortionDefinitionRouter {
        let router: AnyRouter = TestRouting.anyRouter
        private(set) var foodDelegates: [FoodDefinitionDelegate] = []

        func showFoodDefinitionView(delegate: FoodDefinitionDelegate) {
            foodDelegates.append(delegate)
        }
    }

    private struct Screen {
        let presenter: PortionDefinitionPresenter
        let interactor: Interactor
        let router: Router
    }

    private func makeScreen() -> Screen {
        let interactor = Interactor()
        let router = Router()
        return Screen(
            presenter: PortionDefinitionPresenter(interactor: interactor, router: router),
            interactor: interactor,
            router: router
        )
    }

    private func delegate() -> PortionDefinitionDelegate {
        PortionDefinitionDelegate(
            name: "Oat Milk",
            brandName: "Brand",
            barcode: "5012345678900",
            image: nil,
            productFront: nil,
            nutritionPhoto: nil
        )
    }

    // MARK: - What can be moved on from

    /// A serving has to say how many of what, or the food would be defined in terms of a portion
    /// nobody described.
    @Test("Test A Serving Needs A Size And A Name")
    func testAServingNeedsASizeAndAName() {
        let screen = makeScreen()
        screen.presenter.nutritionDefinitionOption = .serving

        screen.presenter.portionName = ""
        #expect(!screen.presenter.canSave)

        screen.presenter.portionName = "glass"
        screen.presenter.portionSize = 0
        #expect(!screen.presenter.canSave)

        screen.presenter.portionSize = 1
        #expect(screen.presenter.canSave)
    }

    /// The other two options describe the food per 100g or per 100ml, which needs nothing typed.
    @Test("Test The Standard Options Need Nothing Typed")
    func testTheStandardOptionsNeedNothingTyped() {
        let screen = makeScreen()

        screen.presenter.nutritionDefinitionOption = .standardMass
        #expect(screen.presenter.canSave)

        screen.presenter.nutritionDefinitionOption = .standardVolume
        #expect(screen.presenter.canSave)
    }

    /// The guard is on the action as well as the button.
    @Test("Test An Incomplete Serving Does Not Move On")
    func testAnIncompleteServingDoesNotMoveOn() {
        let screen = makeScreen()
        screen.presenter.nutritionDefinitionOption = .serving
        screen.presenter.portionName = ""

        screen.presenter.onNextPressed(delegate: delegate())

        #expect(screen.router.foodDelegates.isEmpty)
    }

    // MARK: - Only the chosen branch's fields travel

    @Test("Test A Serving Carries Only Its Own Fields")
    func testAServingCarriesOnlyItsOwnFields() {
        let screen = makeScreen()
        screen.presenter.nutritionDefinitionOption = .serving
        screen.presenter.servingWeight = 250
        screen.presenter.portionSize = 1
        screen.presenter.portionName = "glass"
        // Left over from a branch the user looked at and moved away from.
        screen.presenter.portionWeight = 999
        screen.presenter.portionVolume = 888

        screen.presenter.onNextPressed(delegate: delegate())

        let passed = screen.router.foodDelegates.first
        #expect(passed?.servingWeight == 250)
        #expect(passed?.portionSize == 1)
        #expect(passed?.portionName == "glass")
        #expect(passed?.portionWeight == nil)
        #expect(passed?.portionVolume == nil)
    }

    @Test("Test A Standard Mass Carries Only Its Own Fields")
    func testAStandardMassCarriesOnlyItsOwnFields() {
        let screen = makeScreen()
        screen.presenter.nutritionDefinitionOption = .standardMass
        screen.presenter.portionWeight = 30
        screen.presenter.weightPortionSize = 1
        screen.presenter.weightPortionName = "scoop"
        screen.presenter.servingWeight = 999

        screen.presenter.onNextPressed(delegate: delegate())

        let passed = screen.router.foodDelegates.first
        #expect(passed?.portionWeight == 30)
        #expect(passed?.weightPortionSize == 1)
        #expect(passed?.weightPortionName == "scoop")
        #expect(passed?.servingWeight == nil)
        #expect(passed?.portionVolume == nil)
    }

    @Test("Test A Standard Volume Carries Only Its Own Fields")
    func testAStandardVolumeCarriesOnlyItsOwnFields() {
        let screen = makeScreen()
        screen.presenter.nutritionDefinitionOption = .standardVolume
        screen.presenter.portionVolume = 330
        screen.presenter.volumePortionSize = 1
        screen.presenter.volumePortionName = "can"
        screen.presenter.portionWeight = 999

        screen.presenter.onNextPressed(delegate: delegate())

        let passed = screen.router.foodDelegates.first
        #expect(passed?.portionVolume == 330)
        #expect(passed?.volumePortionSize == 1)
        #expect(passed?.volumePortionName == "can")
        #expect(passed?.portionWeight == nil)
        #expect(passed?.servingWeight == nil)
    }

    /// Everything from the earlier steps rides along regardless of which branch was taken.
    @Test("Test The Earlier Steps Fields Survive Every Branch")
    func testTheEarlierStepsFieldsSurviveEveryBranch() {
        for option in [NutritionDefinitionOption.serving, .standardMass, .standardVolume] {
            let screen = makeScreen()
            screen.presenter.nutritionDefinitionOption = option

            screen.presenter.onNextPressed(delegate: delegate())

            let passed = screen.router.foodDelegates.first
            #expect(passed?.name == "Oat Milk")
            #expect(passed?.brandName == "Brand")
            #expect(passed?.barcode == "5012345678900")
            #expect(passed?.nutritionDefinitionOption == option)
        }
    }

    @Test("Test Appearing Is Tracked As A Screen View")
    func testAppearingIsTrackedAsAScreenView() {
        let screen = makeScreen()

        screen.presenter.onViewAppear(delegate: delegate())

        #expect(screen.interactor.trackedScreenEventNames == ["PortionDefinitionView_Appear"])
    }
}

/// Adding a food to a recipe. It scales from per-100g figures and must pick the right unit for the food.
@MainActor
struct RecipeIngredientAmountPresenterTests {

    private final class RecipeInteractor: SpyGlobalInteractor, RecipeIngredientAmountInteractor { }
    private final class RecipeRouter: RecipeIngredientAmountRouter {
        let router: AnyRouter = TestRouting.anyRouter
    }

    @MainActor
    private final class ItemBox {
        var ingredient: RecipeIngredientModel?
    }

    private func food(method: MeasurementMethod = .weight) -> FoodModel {
        FoodModel(
            ingredientId: "food-1",
            name: "Oats",
            measurementMethod: method,
            nutrients: NutrientMap([.calories: 380, .protein: 13])
        )
    }

    private func recipePresenter() -> RecipeIngredientAmountPresenter {
        RecipeIngredientAmountPresenter(interactor: RecipeInteractor(), router: RecipeRouter())
    }

    @Test("Test Adding An Ingredient To A Recipe Plays A Success Haptic")
    func testAddingAnIngredientToARecipePlaysASuccessHaptic() {
        let recipeInteractor = RecipeInteractor()
        RecipeIngredientAmountPresenter(interactor: recipeInteractor, router: RecipeRouter())
            .confirm(delegate: RecipeIngredientAmountDelegate(food: food(), onConfirm: { _ in }))
        #expect(recipeInteractor.playedHaptics.map { "\($0)" } == ["success"])
    }

    // MARK: - Adding an ingredient to a recipe

    @Test("Test A Recipe Ingredient Takes The Amount And Unit Chosen")
    func testARecipeIngredientTakesTheAmountAndUnitChosen() {
        let presenter = recipePresenter()
        presenter.amountText = "250"
        let box = ItemBox()
        let delegate = RecipeIngredientAmountDelegate(food: food(), onConfirm: { box.ingredient = $0 })

        presenter.confirm(delegate: delegate)

        #expect(box.ingredient?.amount == 250)
        #expect(box.ingredient?.unit == .grams)
        #expect(box.ingredient?.ingredient.ingredientId == "food-1")
    }

    /// A liquid goes into the recipe in millilitres, which is what the recipe's own scaling later
    /// reads to decide how to convert it.
    @Test("Test A Liquid Ingredient Goes In As Millilitres")
    func testALiquidIngredientGoesInAsMillilitres() {
        let presenter = recipePresenter()
        presenter.amountText = "500"
        let box = ItemBox()
        let delegate = RecipeIngredientAmountDelegate(
            food: food(method: .volume),
            onConfirm: { box.ingredient = $0 }
        )

        presenter.confirm(delegate: delegate)

        #expect(box.ingredient?.unit == .milliliters)
    }

    @Test("Test The Recipe Amount Preview Scales From Per 100g")
    func testTheRecipeAmountPreviewScalesFromPer100g() {
        let presenter = recipePresenter()
        presenter.amountText = "50"

        #expect(presenter.calories(food: food()) == 190)
    }

    // MARK: - Amounts that are not numbers

    @Test("Test A Recipe Ingredient Amount That Is Not A Number Scales To Nothing")
    func testARecipeIngredientAmountThatIsNotANumberScalesToNothing() {
        for typed in ["nan", "inf", "-inf", "1e400"] {
            let presenter = recipePresenter()
            presenter.amountText = typed

            #expect(presenter.scale == 0, "\(typed) should not survive as an amount")
            #expect(presenter.calories(food: food()) == 0)
        }
    }

    /// What is stored matters as much as what is drawn: the amount goes onto the recipe, and a
    /// non-finite one would come back out of the document at every later read.
    @Test("Test A Recipe Ingredient Is Stored With A Finite Amount")
    func testARecipeIngredientIsStoredWithAFiniteAmount() {
        for typed in ["nan", "inf", "1e400"] {
            let presenter = recipePresenter()
            presenter.amountText = typed
            let box = ItemBox()
            let delegate = RecipeIngredientAmountDelegate(food: food(), onConfirm: { box.ingredient = $0 })

            presenter.confirm(delegate: delegate)

            #expect(box.ingredient?.amount.isFinite == true)
        }
    }
}
