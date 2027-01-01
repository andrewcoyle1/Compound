//
//  AddMealPhotoTests.swift
//  CompoundUnitTests
//

import Testing
import Foundation
import UIKit
@testable import Compound

/// The foods seen in a photo, each a guess until it is looked at.
extension AddMealPresenterTests {

    private var picture: UIImage {
        UIGraphicsImageRenderer(size: CGSize(width: 1, height: 1)).image { $0.fill(CGRect(x: 0, y: 0, width: 1, height: 1)) }
    }

    /// Toast of 60 g and 150 kcal, in a photo.
    private func screenWithToast() async throws -> (screen: Screen, toast: MealItemModel) {
        let screen = makeScreen()
        screen.interactor.estimate = Self.estimate(of: "Toast")
        await screen.presenter.onPhotoPicked(picture)
        return (screen, try #require(screen.presenter.photoItems.first))
    }

    @Test("Test A Photos Foods Are Guesses Until They Are Opened")
    func testGuesses() async throws {
        let (screen, toast) = try await screenWithToast()
        #expect(screen.presenter.isCheckingPhoto)
        #expect(screen.presenter.guessCount == 1)

        screen.presenter.onGuessPressed(toast)
        #expect(screen.presenter.guessCount == 0)
        #expect(screen.presenter.openGuess == toast)

        screen.presenter.onPhotoDone()
        #expect(!screen.presenter.isCheckingPhoto)
        #expect(names(screen) == ["Toast"])
    }

    @Test("Test All Of Them Are Logged Without Checking Any")
    func testLogsThemAll() async throws {
        let (screen, _) = try await screenWithToast()
        screen.presenter.onLogPressed()
        await TestManagers.eventually { !screen.interactor.savedMeals.isEmpty }
        #expect(screen.interactor.savedMeals.first?.items.map(\.displayName) == ["Toast"])
    }

    @Test("Test A Guess's Amount Changes The Plate")
    func testChangingAGuess() async throws {
        let (screen, toast) = try await screenWithToast()
        screen.presenter.onGuessPressed(toast)
        screen.presenter.onGuessChanged { $0.show(120) }
        #expect(screen.presenter.mealLog.items.first?.amount == 120)
        #expect(screen.presenter.mealLog.items.first?.calories == 300)
        // Nothing is not an amount: the bin takes it off.
        screen.presenter.onGuessChanged { $0.show(0) }
        #expect(screen.presenter.mealLog.items.first?.amount == 120)
        screen.presenter.onGuessRemoved()
        #expect(names(screen).isEmpty)
        #expect(screen.presenter.photoItems.isEmpty)
    }

    @Test("Test A Swapped Food Keeps How Much There Was")
    func testSwap() async throws {
        let (screen, toast) = try await screenWithToast()
        screen.presenter.onGuessPressed(toast)
        screen.presenter.onGuessSwapPressed()
        let picker = try #require(screen.router.pickers.first)
        #expect(picker.mealLog.items.isEmpty)
        picker.onPicked?([food("rye").mealItem(amount: 100)])
        #expect(names(screen) == ["Food rye"])
        #expect(screen.presenter.photoItems.first?.amount == 60)
        #expect(screen.presenter.photoItems.first?.calories == 60)
        #expect(screen.presenter.guessCount == 0)
    }

    @Test("Test A Food The Photo Missed Is Added To It")
    func testMissing() async throws {
        let (screen, _) = try await screenWithToast()
        screen.presenter.onGuessMissingPressed()
        screen.router.pickers.first?.onPicked?([food("jam").mealItem(amount: 20)])
        #expect(screen.presenter.photoItems.map(\.displayName) == ["Toast", "Food jam"])
        #expect(screen.presenter.guessCount == 1)
    }

    @Test("Test A Food Without A Weight Keeps The Amount It Was Picked At")
    func testAtQuantity() {
        let serving = MealItemModel(itemId: "a", sourceType: .recipe, sourceId: "r", displayName: "Chili", amount: 1, unit: "serving")
        let weighed = food("rye").mealItem(amount: 60)
        #expect(serving.atQuantity(of: weighed).amount == 1)
        #expect(weighed.atQuantity(of: serving).amount == 60)
    }
}

extension AddMealPresenterTests {
    @Test("Test A Food Made Because It Wasn't Found Goes On The Plate")
    func testAFoodMadeBecauseItWasntFoundGoesOnThePlate() {
        let screen = makeScreen()
        screen.presenter.search.text = "nan's soda bread"

        screen.presenter.onCreateFoodPressed()
        #expect(screen.router.created.first?.name == "nan's soda bread")
        // Closed without saving, the search goes on.
        screen.router.created.first?.onDidDismiss?()
        #expect(screen.presenter.searchEnds == 0)
        screen.router.created.first?.onSaved?(.mockBanana)

        #expect(screen.presenter.mealLog.items.map(\.sourceId) == ["ing-6"])
        #expect(screen.presenter.search.text.isEmpty)
        // The keyboard goes only after the sheet has: the field takes it back as the sheet closes.
        #expect(screen.presenter.searchEnds == 0)
        screen.router.created.first?.onDidDismiss?()
        #expect(screen.presenter.searchEnds == 1)

        screen.presenter.onJustCaloriesPressed()
        #expect(screen.router.pickerDelegate?.opensOn == .quickAdd)
    }
}
