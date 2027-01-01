//
//  CreateFoodPresenterTests.swift
//  CompoundUnitTests
//

import Foundation
import SwiftUI
import Testing
@testable import Compound

/// A food copied off its label is stored forever and scaled for every serving after that. So a figure given
/// for one portion has to be stored per 100 g, and a figure nobody typed has to stay unknown, not zero.
@MainActor
struct CreateFoodDraftTests {

    private func draft(_ change: (inout CreateFoodDraft) -> Void = { _ in }) -> CreateFoodDraft {
        var draft = CreateFoodDraft(name: " Protein Bar ")
        draft.energy = 210
        change(&draft)
        return draft
    }

    @Test("Test It Needs A Name And Its Calories")
    func testItNeedsANameAndItsCalories() {
        #expect(draft().isComplete)
        #expect(!draft { $0.name = "  " }.isComplete)
        #expect(!draft { $0.energy = nil }.isComplete)
        #expect(!draft { $0.energy = 0 }.isComplete)
        #expect(draft { $0.name = "" }.food(authorId: "me") == nil)
    }

    @Test("Test Figures Per 100 g Are Stored As Typed")
    func testFiguresPerHundredAreStoredAsTyped() throws {
        let food = try #require(draft {
            $0.nutrients = [.protein: 20, .fiber: 0]
            $0.brandName = " Grenade "
            $0.barcode = "5012345678900"
        }.food(authorId: "me"))

        #expect(food.name == "Protein Bar")
        #expect(food.brandName == "Grenade")
        #expect(food.barcode == "5012345678900")
        #expect(food.authorId == "me")
        #expect(food.measurementMethod == .weight)
        #expect(food.calories == 210)
        #expect(food.protein == 20)
        // Typed as nothing, and never typed: only the first is known.
        #expect(food.fiber == 0)
        #expect(food.carbs == nil)
        #expect(food.portionGramsCalculated == nil)
    }

    @Test("Test A Portion's Figures Are Stored Per 100 g, Every One")
    func testAPortionIsStoredPerHundred() throws {
        let food = try #require(draft {
            $0.basis = .portion
            $0.portionAmount = 60
            $0.portionName = "bar"
            $0.nutrients = [.protein: 21, .leucine: 3]
        }.food(authorId: "me"))

        #expect(abs((food.calories ?? 0) - 350) < 0.001)
        #expect(abs((food.protein ?? 0) - 35) < 0.001)
        #expect(abs((food.nutrients[.leucine] ?? 0) - 5) < 0.001)
        #expect(food.servingWeight == 60)
        #expect(food.portionSize == 1)
        #expect(food.portionName == "bar")
        // One bar logged is what the label said of one bar.
        let logged = food.quickAddItem(lastLoggedIn: [])
        #expect(abs((logged.calories ?? 0) - 210) < 0.001)
    }

    /// It used to be saved as though the portion weighed 100 g.
    @Test("Test A Portion Without A Size Can't Be Saved")
    func testAPortionNeedsItsSize() {
        #expect(!draft { $0.basis = .portion }.isComplete)
        #expect(!draft { $0.basis = .portion; $0.portionAmount = 0 }.isComplete)
    }

    @Test("Test A Drink Is Measured In Milliliters")
    func testADrinkIsMeasuredInMilliliters() throws {
        let per100 = try #require(draft { $0.basis = .hundredMilliliters }.food(authorId: "me"))
        #expect(per100.measurementMethod == .volume)

        let can = try #require(draft {
            $0.basis = .portion
            $0.isPortionLiquid = true
            $0.portionAmount = 330
        }.food(authorId: "me"))
        #expect(can.measurementMethod == .volume)
        #expect(can.portionVolume == 330)
        #expect(can.servingWeight == nil)
        #expect(can.volumePortionName?.isEmpty == false)
    }

    @Test("Test Kilojoules Are Stored As Kilocalories")
    func testKilojoulesAreStoredAsKilocalories() throws {
        let food = try #require(draft { $0.energyUnit = .kjoule; $0.energy = 418.4 }.food(authorId: "me"))
        #expect(abs((food.calories ?? 0) - 100) < 0.001)
    }

    @Test("Test Changing The Unit Keeps The Energy")
    func testChangingTheUnitKeepsTheEnergy() {
        var bar = draft()
        bar.read(in: .kjoule)
        #expect(bar.energy == 879)
        bar.read(in: .kcal)
        #expect(bar.energy == 210)
    }

    @Test("Test A Label Fills It In")
    func testALabelFillsItIn() {
        let read = CreateFoodDraft(label: .mockWholeMilk)
        #expect(read.name == "Whole Milk")
        #expect(read.basis == .hundredMilliliters)
        #expect(read.energy == 61)
        #expect(read.nutrients[.protein] == 3.2)
        #expect(read.isComplete)
    }
}

@MainActor
struct CreateFoodPresenterTests {

    private final class Interactor: SpyGlobalInteractor, CreateFoodInteractor {
        var userRecipeTemplates: [RecipeTemplateModel] = []
        func saveRecipeTemplate(_ recipe: RecipeTemplateModel) async throws { }
        var currentUser: UserModel? = UserModel(userId: "user-1")
        private(set) var savedFoods: [FoodModel] = []
        var saveError: Error?

        func saveFood(_ ingredient: FoodModel) async throws {
            if let saveError { throw saveError }
            savedFoods.append(ingredient)
        }
    }

    private final class Router: CreateFoodRouter {
        let router: AnyRouter = TestRouting.anyRouter
        private(set) var alertTitles: [String] = []

        func showSimpleAlert(title: String, subtitle: String?) { alertTitles.append(title) }
    }

    private struct Screen {
        let presenter: CreateFoodPresenter
        let interactor: Interactor
        let router: Router
    }

    private func makeScreen(_ delegate: CreateFoodDelegate = CreateFoodDelegate()) -> Screen {
        let interactor = Interactor()
        let router = Router()
        return Screen(
            presenter: CreateFoodPresenter(interactor: interactor, router: router, delegate: delegate),
            interactor: interactor,
            router: router
        )
    }

    private func type(_ digits: [Int], on presenter: CreateFoodPresenter) {
        for digit in digits { presenter.typing?.press(.digit(digit)) }
    }

    @Test("Test Appearing Is Tracked As A Screen View")
    func testAppearingIsTracked() {
        let screen = makeScreen()
        screen.presenter.onViewAppear()
        #expect(screen.interactor.trackedScreenEventNames == ["CreateFoodView_Appear"])
    }

    @Test("Test Typing Goes On To The Next Blank Figure")
    func testTypingGoesOnToTheNextBlankFigure() {
        let presenter = makeScreen().presenter
        presenter.draft.nutrients[.protein] = 20

        presenter.onFieldPressed(.energy)
        type([2, 1, 0], on: presenter)
        presenter.onTypedPressed()

        #expect(presenter.draft.energy == 210)
        #expect(presenter.field == .carbs)
        #expect(presenter.typing != nil)

        // A zero that was typed is a zero; one that was only looked at isn't.
        type([0], on: presenter)
        presenter.onTypedPressed()
        #expect(presenter.draft.nutrients[.carbs] == 0)
        #expect(presenter.field == .fat)
        presenter.onTypedPressed()
        #expect(presenter.draft.nutrients[.fatTotal] == nil)
        #expect(presenter.typing == nil)
    }

    @Test("Test Clearing A Figure Makes It Unknown")
    func testClearingAFigureMakesItUnknown() {
        let presenter = makeScreen().presenter
        presenter.draft.nutrients[.protein] = 20
        presenter.onFieldPressed(.protein)
        presenter.onClearPressed()
        #expect(presenter.draft.nutrients[.protein] == nil)
    }

    @Test("Test Choosing A Portion Asks How Much It Is")
    func testChoosingAPortionAsksHowMuch() {
        let presenter = makeScreen().presenter
        presenter.draft.basis = .portion
        presenter.onBasisChanged()
        #expect(presenter.field == .portion)
        #expect(presenter.typing != nil)

        // Its figures follow, and a size left out is asked for again after them.
        presenter.onTypedPressed()
        #expect(presenter.field == .energy)
        for _ in 0..<4 {
            type([5], on: presenter)
            presenter.onTypedPressed()
        }
        #expect(presenter.field == .portion)
        type([6, 0], on: presenter)
        presenter.onTypedPressed()
        #expect(presenter.typing == nil)
        #expect(presenter.draft.portionAmount == 60)
    }

    @Test("Test It Says What Its Figures Are For")
    func testItSaysWhatItsFiguresAreFor() {
        var draft = CreateFoodDraft()
        #expect(draft.basisAmount == "100 g")
        draft.basis = .hundredMilliliters
        #expect(draft.basisAmount == "100 ml")
        draft.basis = .portion
        #expect(draft.basisAmount == "1 portion")
        draft.portionName = " bar "
        #expect(draft.basisAmount == "1 bar")
    }

    @Test("Test Saving Stores It Once And Hands It On")
    func testSavingStoresItOnceAndHandsItOn() async {
        var handedOn: [FoodModel] = []
        let screen = makeScreen(CreateFoodDelegate(name: "Bread", barcode: "123", onSaved: { handedOn.append($0) }))
        screen.presenter.draft.energy = 250

        screen.presenter.onSavePressed()
        screen.presenter.onSavePressed()
        await TestManagers.eventually { !handedOn.isEmpty }

        #expect(screen.interactor.savedFoods.map(\.name) == ["Bread"])
        #expect(screen.interactor.savedFoods.first?.barcode == "123")
        #expect(handedOn.map(\.id) == screen.interactor.savedFoods.map(\.id))
        #expect(screen.interactor.trackedEventNames.contains("CreateFoodView_CreateFood_Success"))
        #expect(screen.interactor.playedHaptics.map { "\($0)" } == ["success"])
    }

    @Test("Test A Failed Save Says So And Keeps The Form")
    func testAFailedSaveSaysSo() async {
        var handedOn = 0
        let screen = makeScreen(CreateFoodDelegate(name: "Bread", onSaved: { _ in handedOn += 1 }))
        screen.presenter.draft.energy = 250
        screen.interactor.saveError = URLError(.unknown)

        screen.presenter.onSavePressed()
        await TestManagers.eventually { !screen.router.alertTitles.isEmpty && !screen.presenter.isSaving }

        #expect(screen.presenter.canSave)
        #expect(handedOn == 0)
        #expect(screen.interactor.trackedEventNames.contains("CreateFoodView_CreateFood_Fail"))
    }

    @Test("Test Nobody Signed In Saves Nothing")
    func testNobodySignedInSavesNothing() {
        let screen = makeScreen(CreateFoodDelegate(name: "Bread"))
        screen.interactor.currentUser = nil
        screen.presenter.draft.energy = 250
        screen.presenter.onSavePressed()
        #expect(!screen.presenter.isSaving)
        #expect(!screen.interactor.trackedEventNames.contains("CreateFoodView_CreateFood_Start"))
    }

    @Test("Test Closing Asks Only Once Something Was Entered")
    func testClosingAsksOnlyOnceSomethingWasEntered() {
        let presenter = makeScreen().presenter
        #expect(!presenter.hasUnsavedChanges)
        presenter.draft.nutrients[.protein] = 3
        #expect(presenter.hasUnsavedChanges)
    }

    @Test("Test A Label Keeps The Name And Barcode There Already")
    func testALabelKeepsWhatIsThere() {
        let screen = makeScreen(CreateFoodDelegate(name: "Nan's Oats", barcode: "123"))
        screen.presenter.onPhotographLabelPressed()
        screen.presenter.scan?.onLabelRead?(.mockRolledOats)

        #expect(screen.presenter.draft.name == "Nan's Oats")
        #expect(screen.presenter.draft.barcode == "123")
        #expect(screen.presenter.draft.energy == 389)
        #expect(screen.presenter.isFromLabel)
    }

    @Test("Test A Scanned Barcode Lands In The Food")
    func testAScannedBarcodeLandsInTheFood() {
        let screen = makeScreen()
        screen.presenter.onBarcodeScannerPressed()
        screen.presenter.scan?.onBarcodeScanned?("5012345678900")
        screen.presenter.scan?.onClose?()
        #expect(screen.presenter.scan == nil)
        #expect(screen.presenter.draft.barcode == "5012345678900")
    }

    /// The keypad and the camera take the same place in the foot.
    @Test("Test The Camera And The Keypad Take Turns")
    func testTheCameraAndTheKeypadTakeTurns() {
        let presenter = makeScreen().presenter
        presenter.onFieldPressed(.protein)
        presenter.onPhotographLabelPressed()
        #expect(presenter.typing == nil)
        #expect(presenter.scan?.onLabelRead != nil)

        presenter.onFieldPressed(.protein)
        #expect(presenter.typing != nil)
        #expect(presenter.scan == nil)
    }

    // MARK: - Its picture

    @Test("Test The Name Picks The Picture Until The User Does")
    func testTheNamePicksThePictureUntilTheUserDoes() {
        let presenter = makeScreen(CreateFoodDelegate(name: "Banana Bread")).presenter
        #expect(presenter.shownPicture == .bananaBread)
        #expect(presenter.draft.picture == nil)

        presenter.onPicturePressed()
        #expect(presenter.isChoosingPicture)
        presenter.onPicturePicked(.banana)
        #expect(!presenter.isChoosingPicture)
        #expect(presenter.shownPicture == .banana)

        presenter.onPictureCleared()
        #expect(presenter.shownPicture == .bananaBread)
        #expect(presenter.draft.picture == nil)
    }

    @Test("Test A Picked Picture Is Saved With No Photo")
    func testAPickedPictureIsSaved() async {
        let screen = makeScreen(CreateFoodDelegate(name: "Nan's Tart"))
        screen.presenter.draft.energy = 250
        screen.presenter.onPicturePicked(.apple)

        screen.presenter.onSavePressed()
        await TestManagers.eventually { !screen.interactor.savedFoods.isEmpty }

        #expect(screen.interactor.savedFoods.first?.picture == "apple")
        #expect(screen.interactor.savedFoods.first?.chosenPicture == .apple)
        #expect(screen.interactor.savedFoods.first?.imageURL == nil)
    }

    @Test("Test A Picture Of The Name's Choosing Isn't Stored")
    func testANamesPictureIsNotStored() {
        var draft = CreateFoodDraft(name: "Bread")
        draft.energy = 250
        #expect(draft.food(authorId: "me")?.picture == nil)
    }

    @Test("Test A Label Keeps The Picture, And Closing Asks About It")
    func testALabelKeepsThePicture() {
        let screen = makeScreen()
        screen.presenter.onPicturePicked(.shake)
        #expect(screen.presenter.hasUnsavedChanges)
        screen.presenter.onPhotographLabelPressed()
        screen.presenter.scan?.onLabelRead?(.mockRolledOats)
        #expect(screen.presenter.draft.picture == .shake)
    }

    /// One drawn in a newer build isn't here to show, and must not be lost.
    @Test("Test A Picture This Build Lacks Is Kept")
    func testAPictureThisBuildLacksIsKept() {
        let food = FoodModel(name: "Bread", picture: "dragonFruit")
        #expect(food.chosenPicture == nil)
        #expect(food.withAuthorId("me").picture == "dragonFruit")
    }
}
