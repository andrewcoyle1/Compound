//
//  EditFoodTests.swift
//  CompoundUnitTests
//

import Foundation
import SwiftUI
import Testing
@testable import Compound

/// A saved food being changed. What the page doesn't show, and every figure left alone, has to come back out
/// exactly as it was stored.
@MainActor
struct EditFoodDraftTests {

    private static let stored = Date(timeIntervalSince1970: 1_700_000_000)

    private func bar(_ nutrients: NutrientMap = [.calories: 351.3, .protein: 33.3, .sodiumMg: 17]) -> FoodModel {
        FoodModel(
            ingredientId: "bar",
            authorId: "me",
            name: "Protein Bar",
            brandName: "Grenade",
            description: "From the shop",
            nutrients: nutrients,
            barcode: "5012345678900",
            servingWeight: 60,
            portionSize: 1,
            portionName: "bar",
            imageURL: "https://example.com/bar.jpg",
            picture: "drawnInANewerVersion",
            dateCreated: Self.stored,
            dateModified: Self.stored,
            clickCount: 4
        )
    }

    private func saved(_ food: FoodModel, _ change: (inout CreateFoodDraft) -> Void) throws -> FoodModel {
        var draft = CreateFoodDraft(editing: food)
        change(&draft)
        return try #require(draft.food(authorId: "someone"))
    }

    @Test("Test Only What Was Changed Changes")
    func testOnlyWhatWasChangedChanges() throws {
        let food = try saved(bar()) { $0.name = " Oat Bar "; $0.nutrients[.protein] = 20 }
        #expect(food.ingredientId == "bar")
        #expect(food.authorId == "me")
        #expect(food.name == "Oat Bar")
        #expect(food.nutrients == [.calories: 351.3, .protein: 20, .sodiumMg: 17])
        #expect(food.description == "From the shop")
        #expect(food.imageURL == "https://example.com/bar.jpg")
        #expect(food.picture == "drawnInANewerVersion")
        #expect(food.dateCreated == Self.stored)
        #expect(food.dateModified > Self.stored)
        #expect(food.clickCount == 4)
        #expect([food.servingWeight, food.portionSize] == [60, 1])
    }

    @Test("Test Looking At The Figures Another Way Is No Change")
    func testLookingAnotherWayIsNoChange() throws {
        let before = CreateFoodDraft(editing: bar())
        var draft = before
        draft.show(for: .portion)
        #expect(abs((draft.energy ?? 0) - 210.78) < 0.001)
        #expect(draft.isSame(as: before))
        draft.read(in: .kjoule)
        #expect(draft.isSame(as: before))
        let food = try #require(draft.food(authorId: "me"))
        #expect(food.nutrients == bar().nutrients)
        draft.show(for: .hundredGrams)
        draft.nutrients[.protein] = 34
        #expect(!draft.isSame(as: before))
    }

    @Test("Test A Figure Typed For A Portion Is Stored Per 100 g")
    func testAFigureTypedForAPortion() throws {
        let food = try saved(bar()) { $0.show(for: .portion); $0.nutrients[.protein] = 12 }
        #expect(abs((food.protein ?? 0) - 20) < 0.001)
        #expect(food.calories == 351.3)
    }

    /// 40 g for half a cup: the half is what + logs, and is lost if the portion is written again.
    @Test("Test A Portion Left Alone Stays As It Was Stored")
    func testAPortionLeftAlone() throws {
        #expect(CreateFoodDraft(editing: .mockRolledOats).portionAmount == 80)
        let food = try saved(.mockRolledOats) { $0.name = "Oats" }
        #expect([food.portionWeight, food.weightPortionSize] == [40, 0.5])
        #expect(food.weightPortionName == "cup")

        let changed = try saved(.mockRolledOats) { $0.portionAmount = 90 }
        #expect([changed.portionWeight, changed.weightPortionSize] == [90, 1])
        #expect(changed.servingUnits == [ServingUnit(name: "cup", grams: 90)])
        #expect(changed.calories == 389)
    }

    @Test("Test A Portion Can Be Added And Taken Away")
    func testAPortionAddedAndTakenAway() throws {
        let none = try saved(bar()) { $0.portionName = ""; $0.portionAmount = nil }
        #expect(none.servingUnits.isEmpty)
        #expect(none.servingWeight == nil)
        let slice = try saved(none) { $0.portionName = "slice"; $0.portionAmount = 30 }
        #expect(slice.servingUnits == [ServingUnit(name: "slice", grams: 30)])
        var named = CreateFoodDraft(editing: none)
        named.portionName = "slice"
        #expect(!named.isComplete)
    }

    @Test("Test A Food By Weight Can Turn Out To Be A Drink")
    func testGramsToMilliliters() throws {
        let food = try saved(bar()) { $0.show(for: .hundredMilliliters) }
        #expect(food.measurementMethod == .volume)
        #expect(food.nutrients == bar().nutrients)
        #expect(food.servingWeight == nil)
        #expect(food.servingUnits == [ServingUnit(name: "bar", grams: 60)])
    }

    @Test("Test Water Can Be Renamed, And A Food Without Calories Still Needs Them")
    func testNoCalories() {
        #expect(CreateFoodDraft(editing: bar([.calories: 0])).isComplete)
        #expect(!CreateFoodDraft(editing: bar([.protein: 3])).isComplete)
    }

    @Test("Test A Label Goes Over What Was There")
    func testALabelGoesOverIt() {
        var draft = CreateFoodDraft(editing: bar())
        draft.show(for: .portion)
        draft.read(FoodModel(name: "Label", nutrients: [.calories: 400, .protein: 30]))
        #expect(draft.basis == .hundredGrams)
        #expect(draft.energy == 400)
        #expect(draft.name == "Protein Bar")
        #expect(draft.nutrients[.protein] == 30)
        #expect(abs((draft.nutrients[.sodiumMg] ?? 0) - 17) < 0.001)

        // Milligrams of sodium in 100 g are not those in 100 ml.
        draft.read(FoodModel(name: "Label", measurementMethod: .volume, nutrients: [.calories: 40]))
        #expect(draft.isLiquid)
        #expect(draft.nutrients[.sodiumMg] == nil)
    }
}

@MainActor
struct EditFoodPresenterTests {

    private final class Interactor: SpyGlobalInteractor, CreateFoodInteractor {
        var currentUser: UserModel? = UserModel(userId: "user-1")
        var userRecipeTemplates: [RecipeTemplateModel] = []
        private(set) var savedFoods: [FoodModel] = []
        private(set) var savedRecipes: [RecipeTemplateModel] = []
        var saveError: Error?

        func saveFood(_ ingredient: FoodModel) async throws {
            if let saveError { throw saveError }
            savedFoods.append(ingredient)
        }

        func saveRecipeTemplate(_ recipe: RecipeTemplateModel) async throws { savedRecipes.append(recipe) }
    }

    private final class Router: CreateFoodRouter {
        let router: AnyRouter = TestRouting.anyRouter
        private(set) var alertTitles: [String] = []
        func showSimpleAlert(title: String, subtitle: String?) { alertTitles.append(title) }
    }

    private let garlic = FoodModel(ingredientId: "garlic", authorId: "user-1", name: "Garlic", nutrients: [.calories: 98])

    private func recipe(_ name: String, with food: FoodModel, by author: String = "user-1") -> RecipeTemplateModel {
        RecipeTemplateModel.newRecipeTemplate(
            name: name,
            authorId: author,
            ingredients: [
                RecipeIngredientModel(ingredient: .mockOliveOil, amount: 10),
                RecipeIngredientModel(ingredient: food, amount: 20)
            ],
            servingQuantity: 2.5
        )
    }

    @Test("Test It Saves Over The Food Once Something Changed")
    func testItSavesOverTheFood() async {
        let interactor = Interactor()
        var handedOn: [FoodModel] = []
        let presenter = CreateFoodPresenter(
            interactor: interactor,
            router: Router(),
            delegate: CreateFoodDelegate(editing: garlic, onSaved: { handedOn.append($0) })
        )
        #expect(presenter.isEditing)
        #expect(!presenter.isHandedOn)
        #expect(!presenter.hasUnsavedChanges)
        #expect(!presenter.canSave)

        presenter.draft.energy = 149
        #expect(presenter.canSave)
        presenter.onSavePressed()
        presenter.onSavePressed()
        await TestManagers.eventually { !presenter.isSaving }

        #expect(interactor.savedFoods.map(\.id) == ["garlic"])
        #expect(interactor.savedFoods.first?.calories == 149)
        #expect(handedOn.count == 1)
        #expect(interactor.trackedEventNames.contains("CreateFoodView_EditFood_Success"))
    }

    /// A recipe holds a copy of each food, so it would go on counting the old figures.
    @Test("Test The User's Recipes With It Change Too")
    func testRecipesWithItChangeToo() async throws {
        let interactor = Interactor()
        interactor.userRecipeTemplates = [
            recipe("Aioli", with: garlic), recipe("Oats", with: .mockRolledOats), recipe("Theirs", with: garlic, by: "someone")
        ]
        let presenter = CreateFoodPresenter(interactor: interactor, router: Router(), delegate: CreateFoodDelegate(editing: garlic))
        #expect(presenter.recipesWithIt.map(\.name) == ["Aioli"])
        presenter.draft.energy = 149
        presenter.onSavePressed()
        await TestManagers.eventually { !presenter.isSaving }

        #expect(interactor.savedRecipes.count == 1)
        let aioli = try #require(interactor.savedRecipes.first)
        #expect(aioli.id == interactor.userRecipeTemplates.first?.id)
        #expect(aioli.ingredients.map(\.ingredient.calories) == [884, 149])
        #expect(aioli.ingredients.map(\.amount) == [10, 20])
        #expect(aioli.servingQuantity == 2.5)
    }

    @Test("Test A Failed Save Changes No Recipe And Says So")
    func testAFailedSave() async {
        let interactor = Interactor()
        interactor.userRecipeTemplates = [recipe("Aioli", with: garlic)]
        interactor.saveError = URLError(.unknown)
        let router = Router()
        let presenter = CreateFoodPresenter(interactor: interactor, router: router, delegate: CreateFoodDelegate(editing: garlic))
        presenter.draft.name = "Garlic Clove"
        presenter.onSavePressed()
        await TestManagers.eventually { !presenter.isSaving }
        #expect(interactor.savedRecipes.isEmpty)
        #expect(router.alertTitles == ["Unable to Save Food"])
    }

    @Test("Test A Portion Taken Away While The Figures Are For It")
    func testThePortionTakenAway() {
        let presenter = CreateFoodPresenter(
            interactor: Interactor(),
            router: Router(),
            delegate: CreateFoodDelegate(editing: .mockGreekYogurt)
        )
        #expect(presenter.bases.contains(.portion))
        presenter.onBasisPicked(.portion)
        presenter.onFieldPressed(.portion)
        presenter.onClearPressed()
        #expect(presenter.draft.basis == .hundredGrams)
        #expect(abs((presenter.draft.energy ?? 0) - 97) < 0.001)
        #expect(!presenter.bases.contains(.portion))
    }
}

/// A saved recipe being changed.
@MainActor
struct EditRecipeTests {

    private final class Interactor: SpyGlobalInteractor, CreateRecipeInteractor {
        var currentUser: UserModel? = UserModel(userId: "user1")
        var foods: [FoodModel] = []
        var userRecipeTemplates: [RecipeTemplateModel] = []
        private(set) var saved: [RecipeTemplateModel] = []
        func saveRecipeTemplate(_ recipe: RecipeTemplateModel) async throws { saved.append(recipe) }
    }

    private final class Router: CreateRecipeRouter {
        let router: AnyRouter = TestRouting.anyRouter
        func showAddMealView(delegate: AddMealDelegate) { }
    }

    @Test("Test It Saves Over The Recipe Once Something Changed")
    func testItSavesOverTheRecipe() async throws {
        let pizza = RecipeTemplateModel.mockMargheritaPizza
        let interactor = Interactor()
        let presenter = CreateRecipePresenter(interactor: interactor, router: Router(), delegate: CreateRecipeDelegate(editing: pizza))
        #expect(!presenter.hasUnsavedChanges)
        #expect(!presenter.canSave)

        // A blank step, which opening the method adds, is no change.
        presenter.onMethodPressed()
        #expect(!presenter.hasUnsavedChanges)
        presenter.draft.servings = 3
        presenter.draft.ingredients[0].amount = 250
        #expect(presenter.canSave)
        presenter.onSavePressed()
        await TestManagers.eventually { !presenter.isSaving }

        #expect(interactor.saved.count == 1)
        let saved = try #require(interactor.saved.first)
        #expect(saved.id == pizza.id)
        #expect(saved.servingQuantity == 3)
        #expect(saved.ingredients.map(\.amount) == [250, 100, 150])
        #expect(saved.ingredients.map(\.unit) == pizza.ingredients.map(\.unit))
        #expect(saved.description == pizza.description)
        #expect(saved.dateCreated == pizza.dateCreated)
        #expect(saved.bookmarkCount == 22)
        #expect(interactor.trackedEventNames.contains("CreateRecipeView_EditRecipe_Success"))
    }
}
