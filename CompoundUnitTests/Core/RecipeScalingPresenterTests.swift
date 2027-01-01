//
//  RecipeScalingPresenterTests.swift
//  CompoundUnitTests
//
//  Created by Andrew Coyle on 25/09/2026.
//

import Testing
import Foundation
import SwiftUI
@testable import Compound

/// The servings stepper on a recipe's own screen.
@MainActor
struct RecipeDetailServingsPresenterTests {

    private final class Interactor: SpyGlobalInteractor, RecipeDetailInteractor {
        var currentUser: UserModel?
        var userRecipeTemplates: [RecipeTemplateModel] = []
        func isFavouriteRecipe(id: String) -> Bool { false }
        func setFavouriteRecipe(id: String, isFavourite: Bool) async throws { }
        func deleteRecipeTemplate(id: String) async throws { }
        var userMeals: [MealLogModel] = []
        func addMeal(_ meal: MealLogModel) async throws { }
    }

    /// `showDevSettingsView()` unguarded — the test target builds without `-DDEV`.
    private final class Router: RecipeDetailRouter {
        let router: AnyRouter = TestRouting.anyRouter
        func showDevSettingsView() { }
        func showCreateRecipeView(delegate: CreateRecipeDelegate) { }
    }

    private func presenter() -> RecipeDetailPresenter {
        RecipeDetailPresenter(interactor: Interactor(), router: Router())
    }

    /// Makes 4 servings from 400g of a 150kcal/100g mince and 100g of a 20g-protein bean.
    private func recipe() -> RecipeTemplateModel {
        RecipeTemplateModel.newRecipeTemplate(
            name: "Chilli",
            authorId: "user-1",
            ingredients: [
                RecipeIngredientModel(
                    ingredient: FoodModel(name: "Mince", nutrients: NutrientMap([.calories: 150])),
                    amount: 400,
                    unit: .grams
                ),
                RecipeIngredientModel(
                    ingredient: FoodModel(name: "Beans", nutrients: NutrientMap([.protein: 20])),
                    amount: 100,
                    unit: .grams
                )
            ],
            servingQuantity: 4
        )
    }

    @Test("Test The Recipe As Written")
    func testTheRecipeAsWritten() {
        let chilli = recipe()
        let presenter = presenter()

        presenter.onServingsChanged(4)
        #expect(presenter.scaledAmount(chilli.ingredients[0], recipe: chilli) == 400)
        #expect(presenter.scaledNutrients(recipe: chilli)[.calories] == 600)
    }

    @Test("Test Stepping Scales Every Ingredient And The Nutrition")
    func testSteppingScalesEveryIngredientAndTheNutrition() {
        let chilli = recipe()
        let presenter = presenter()

        presenter.onServingsChanged(6)

        #expect(presenter.scaledAmount(chilli.ingredients[0], recipe: chilli) == 600)
        #expect(presenter.scaledAmount(chilli.ingredients[1], recipe: chilli) == 150)
        #expect(presenter.scaledNutrients(recipe: chilli)[.calories] == 900)
        #expect(presenter.scaledNutrients(recipe: chilli)[.protein] == 30)
    }

    /// Thirds of 100g print to one decimal place rather than a tail of threes.
    @Test("Test A Fractional Serving Rounds The Amounts")
    func testAFractionalServingRoundsTheAmounts() {
        let chilli = recipe()
        let presenter = presenter()

        presenter.onServingsChanged(1.5)

        #expect(presenter.servings(recipe: chilli) == 1.5)
        #expect(presenter.scaledAmount(chilli.ingredients[1], recipe: chilli) == 37.5)
    }

    @Test("Test Servings Cannot Step Below Half Or To Something Not A Number")
    func testServingsCannotStepBelowHalfOrToSomethingNotANumber() {
        let chilli = recipe()
        let presenter = presenter()

        presenter.onServingsChanged(0)
        #expect(presenter.servings(recipe: chilli) == 0.5)

        presenter.onServingsChanged(.nan)
        #expect(presenter.servings(recipe: chilli) == 0.5)
    }

    @Test("Test Stepping Servings Plays A Selection Haptic")
    func testSteppingServingsPlaysASelectionHaptic() {
        let interactor = Interactor()
        let presenter = RecipeDetailPresenter(interactor: interactor, router: Router())

        presenter.onServingsChanged(2)

        #expect(interactor.playedHaptics.map { "\($0)" } == ["selection"])
    }
}
