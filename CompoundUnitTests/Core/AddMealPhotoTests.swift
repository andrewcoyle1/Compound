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
        screen.presenter.onPhotoPicked(picture)
        await screen.presenter.onEstimatePressed()
        return (screen, try #require(screen.presenter.guesses.first))
    }

    @Test("Test A Photos Foods Are Guesses Until They Are Opened, And Off The Plate Until Added")
    func testGuesses() async throws {
        let (screen, toast) = try await screenWithToast()
        #expect(screen.presenter.isChecking)
        #expect(screen.presenter.check?.guessCount == 1)
        #expect(screen.interactor.draftWrites.isEmpty)

        screen.presenter.onGuessPressed(toast)
        #expect(screen.presenter.check?.guessCount == 0)
        #expect(screen.presenter.check?.open == toast)

        screen.presenter.onCheckClosed()
        #expect(!screen.presenter.isChecking)
        #expect(names(screen).isEmpty)
        #expect(screen.presenter.pendingCount == 1)

        screen.presenter.onAddGuessesPressed()
        #expect(names(screen) == ["Toast"])
        #expect(screen.presenter.broughtTiles.map(\.displayName) == ["Toast"])
        #expect(screen.presenter.pendingCount == nil)
    }

    @Test("Test All Of Them Are Logged Without Checking Any, Marked As Estimates")
    func testLogsThemAll() async throws {
        let (screen, _) = try await screenWithToast()
        screen.presenter.onLogPressed()
        await TestManagers.eventually { !screen.interactor.savedMeals.isEmpty }
        #expect(screen.interactor.savedMeals.first?.items.map(\.displayName) == ["Toast"])
        #expect(screen.interactor.savedMeals.first?.items.first?.isEstimate == true)
    }

    @Test("Test A Guess's Amount Changes, And Nothing Is Not An Amount")
    func testChangingAGuess() async throws {
        let (screen, toast) = try await screenWithToast()
        screen.presenter.onGuessPressed(toast)
        screen.presenter.onGuessChanged { $0.show(120) }
        #expect(screen.presenter.guesses.first?.amount == 120)
        #expect(screen.presenter.guesses.first?.calories == 300)
        screen.presenter.onGuessChanged { $0.show(0) }
        #expect(screen.presenter.guesses.first?.amount == 120)
        screen.presenter.onGuessRemoved()
        #expect(screen.presenter.guesses.isEmpty)
        #expect(screen.presenter.check?.open == nil)
    }

    @Test("Test A Swapped Food Keeps How Much There Was, And Is No Estimate")
    func testSwap() async throws {
        let (screen, toast) = try await screenWithToast()
        screen.presenter.onGuessPressed(toast)
        screen.presenter.onGuessSwapPressed()
        let picker = try #require(screen.router.pickers.first)
        #expect(picker.mealLog.items.isEmpty)
        picker.onPicked?([food("rye").mealItem(amount: 100)])
        #expect(screen.presenter.guesses.map(\.displayName) == ["Food rye"])
        #expect(screen.presenter.guesses.first?.amount == 60)
        #expect(screen.presenter.guesses.first?.calories == 60)
        #expect(screen.presenter.guesses.first?.isEstimate == nil)
        #expect(screen.presenter.check?.guessCount == 0)
    }

    @Test("Test A Food The Photo Missed Is Added To It")
    func testMissing() async throws {
        let (screen, _) = try await screenWithToast()
        screen.presenter.onGuessMissingPressed()
        screen.router.pickers.first?.onPicked?([food("jam").mealItem(amount: 20)])
        #expect(screen.presenter.guesses.map(\.displayName) == ["Toast", "Food jam"])
        #expect(screen.presenter.check?.guessCount == 1)
    }

    @Test("Test A Food That Was On The Plate Already Has Both Amounts")
    func testAddedToTheSameFood() async throws {
        let (screen, toast) = try await screenWithToast()
        screen.presenter.bring([toast.with(amount: 40)])
        #expect(screen.presenter.itemsWithGuesses.map(\.amount) == [100])
        screen.presenter.onAddGuessesPressed()
        #expect(screen.presenter.mealLog.items.map(\.amount) == [100])
    }

    // MARK: - Before it is sent

    @Test("Test A Photo Is Sent Once Estimate Is Pressed, With What Was Said About It")
    func testDescribedFirst() async {
        let screen = makeScreen()
        screen.interactor.estimate = Self.estimate(of: "Toast")
        screen.presenter.onPhotoPicked(picture)
        #expect(screen.presenter.isChecking)
        #expect(screen.presenter.check?.isBeforeEstimate == true)
        #expect(screen.interactor.notes.isEmpty)

        screen.presenter.onNoteChanged("fried in butter")
        await screen.presenter.onEstimatePressed()
        #expect(screen.interactor.notes == ["fried in butter"])
        #expect(screen.presenter.check?.isBeforeEstimate == false)
        #expect(screen.presenter.check?.hasNewNote == false)
        #expect(screen.presenter.guesses.map(\.displayName) == ["Toast"])
    }

    @Test("Test A Photo Taken Again Keeps What Was Said, And Waits Again")
    func testRetakenKeepsTheNote() async throws {
        let (screen, _) = try await screenWithToast()
        screen.presenter.onNoteChanged("on rye")
        screen.presenter.onPhotoPicked(picture)
        #expect(screen.presenter.check?.note == "on rye")
        #expect(screen.presenter.check?.isBeforeEstimate == true)
        #expect(screen.presenter.guesses.isEmpty)
        #expect(screen.interactor.notes.count == 1)
    }

    @Test("Test Two Taps On Estimate Ask Once")
    func testTwoTapsAskOnce() async {
        let screen = makeScreen()
        screen.interactor.estimate = Self.estimate(of: "Toast")
        screen.presenter.onPhotoPicked(picture)
        screen.interactor.whileAnalyzing = { await screen.presenter.onEstimatePressed() }
        await screen.presenter.onEstimatePressed()
        #expect(screen.interactor.notes.count == 1)
        #expect(screen.presenter.guesses.map(\.displayName) == ["Toast"])
    }

    // MARK: - A note

    @Test("Test A Note Goes With The Photo, And What Was Put Right Stays")
    func testNote() async throws {
        let screen = makeScreen()
        screen.interactor.estimate = Self.estimate(of: ["Toast", "Jam", "Tea"])
        screen.presenter.onPhotoPicked(picture)
        await screen.presenter.onEstimatePressed()
        #expect(screen.interactor.notes == [nil])
        #expect(screen.presenter.check?.hasNewNote == false)
        let toast = screen.presenter.guesses[0]
        screen.presenter.onGuessPressed(toast)
        screen.presenter.onGuessChanged { $0.show(90) }
        screen.presenter.onGuessPressed(screen.presenter.guesses[1])
        screen.presenter.onGuessRemoved()

        screen.presenter.onNoteChanged("with butter ")
        #expect(screen.presenter.check?.hasNewNote == true)
        screen.interactor.estimate = Self.estimate(of: ["Toast", "Jam", "Butter"])
        await screen.presenter.onEstimatePressed()

        #expect(screen.interactor.notes.last == "with butter")
        #expect(screen.presenter.check?.hasNewNote == false)
        // The jam was taken off, so only a note that names it brings it back. The tea is no longer seen.
        #expect(screen.presenter.guesses.map(\.displayName) == ["Toast", "Butter"])
        #expect(screen.presenter.guesses.map(\.amount) == [90, 60])
        #expect(screen.presenter.check?.guessCount == 1)

        screen.presenter.onNoteChanged("with butter and jam")
        await screen.presenter.onEstimatePressed()
        #expect(screen.presenter.guesses.map(\.displayName) == ["Toast", "Jam", "Butter"])
    }

    @Test("Test No New Answer Leaves The Foods There Were")
    func testNoNewAnswer() async throws {
        let (screen, toast) = try await screenWithToast()
        screen.presenter.onNoteChanged("on rye")
        screen.interactor.estimate = "nonsense"
        await screen.presenter.onEstimatePressed()
        #expect(screen.presenter.guesses == [toast])
        #expect(screen.presenter.checkEstimate.state == .failed)
        #expect(screen.presenter.check?.hasNewNote == true)
    }

    @Test("Test Words After A Photo Add To What Waits")
    func testWordsAfterAPhoto() async throws {
        let (screen, _) = try await screenWithToast()
        screen.presenter.onCheckClosed()
        screen.interactor.estimate = Self.estimate(of: "Soup")
        screen.presenter.search.text = "soup"
        await screen.presenter.onEstimateWordsPressed()
        #expect(screen.presenter.guesses.map(\.displayName) == ["Toast", "Soup"])
    }

    // MARK: - Left behind

    @Test("Test Logging The Plate Asks About Foods That Weren't Added", arguments: [true, false])
    func testLoggingAsks(adds: Bool) async throws {
        let (screen, _) = try await screenWithToast()
        screen.presenter.onCheckClosed()
        screen.presenter.bring([food("rye").mealItem(amount: 60)])
        screen.presenter.onLogPressed()
        #expect(screen.router.shown == ["notAdded 1"])
        #expect(screen.interactor.savedMeals.isEmpty)

        (adds ? screen.router.onAddGuesses : screen.router.onWithoutGuesses)?()
        #expect(await TestManagers.eventually { screen.interactor.savedMeals.count == 1 })
        #expect(screen.interactor.savedMeals.first?.items.map(\.displayName) == (adds ? ["Food rye", "Toast"] : ["Food rye"]))
    }

    @Test("Test Closing On Them Asks, And Added They Are In The Draft")
    func testClosingAsks() async throws {
        let (screen, _) = try await screenWithToast()
        screen.presenter.onClosePressed()
        #expect(screen.router.shown == ["leftBehind 1"])
        #expect(screen.interactor.draftDeletes == 0)
        screen.router.onAddGuesses?()
        #expect(await TestManagers.eventually { screen.interactor.draftWrites.last?.items.map(\.displayName) == ["Toast"] })
        #expect(screen.interactor.draftDeletes == 0)
    }

    // MARK: - The user's own foods

    @Test("Test A Food Of The User's Own Gives Its Figures To A Guess Of Its Name")
    func testOwnFigures() async throws {
        let screen = makeScreen { $0.foods = [FoodModel(ingredientId: "mine", authorId: "user-1", name: "Tôast", nutrients: [.calories: 400, .fiber: 10])] }
        screen.interactor.estimate = Self.estimate(of: ["Toast"], withIds: false)
        screen.presenter.onPhotoPicked(picture)
        await screen.presenter.onEstimatePressed()
        let guess = try #require(screen.presenter.guesses.first)
        #expect(guess.sourceId == "mine")
        #expect(guess.amount == 60)
        #expect(guess.calories == 240)
        #expect(guess.nutrients[.fiber] == 6)
        #expect(guess.isEstimate == true)
        screen.presenter.onGuessPressed(guess)
        #expect(screen.presenter.isOpenGuessOwnFood)

        // With the amount put right too, nothing about it is a guess.
        screen.presenter.onGuessChanged { $0.show(50) }
        #expect(screen.presenter.guesses.first?.isEstimate == nil)
        screen.presenter.onLogPressed()
        #expect(await TestManagers.eventually { screen.interactor.savedMeals.count == 1 })
        #expect(screen.interactor.savedExternalFoods.isEmpty)
    }

    @Test("Test Of Two Foods Of One Name The One Eaten Last Is Used")
    func testSameName() {
        let first = FoodModel(ingredientId: "a", authorId: "user-1", name: "Toast", nutrients: [.calories: 100])
        let second = FoodModel(ingredientId: "b", authorId: "user-1", name: "toast", nutrients: [.calories: 200])
        let guess = MealItemModel(
            itemId: "g", sourceType: .ingredient, sourceId: "new", displayName: "Toast",
            amount: 50, unit: "g", resolvedGrams: 50, nutrients: [.calories: 1], isEstimate: true
        )
        let meals = [meal(id: "1", date: daysAgo(2), items: [second.mealItem(amount: 10)]), meal(id: "2", date: daysAgo(1), items: [first.mealItem(amount: 10)])]
        #expect([guess].takingFigures(from: [first, second], loggedIn: meals).map(\.sourceId) == ["a"])
        // One with no calories, or measured in milliliters, has no figures to give.
        let empty = FoodModel(ingredientId: "c", authorId: "user-1", name: "Toast", nutrients: [:])
        let drink = FoodModel(ingredientId: "d", authorId: "user-1", name: "Toast", measurementMethod: .volume, nutrients: [.calories: 50])
        #expect([guess].takingFigures(from: [empty, drink], loggedIn: []) == [guess])
    }

    @Test("Test New Foods Are Saved Once Their Meal Is Logged, And Not Before")
    func testNewFoods() async throws {
        let screen = makeScreen()
        screen.interactor.estimate = Self.estimate(of: ["Toast", "Jam", "Jam"], withIds: false)
        screen.presenter.onPhotoPicked(picture)
        await screen.presenter.onEstimatePressed()
        // Named twice, it is one food.
        #expect(screen.presenter.guesses.map(\.amount) == [60, 120])
        screen.presenter.onGuessPressed(screen.presenter.guesses[1])
        screen.presenter.onGuessRemoved()
        screen.presenter.onAddGuessesPressed()
        #expect(screen.interactor.savedExternalFoods.isEmpty)

        screen.presenter.onLogPressed()
        #expect(await TestManagers.eventually { !screen.interactor.savedExternalFoods.isEmpty })
        let saved = try #require(screen.interactor.savedExternalFoods.first)
        #expect(screen.interactor.savedExternalFoods.count == 1)
        #expect(saved.name == "Toast")
        #expect(saved.ingredientId == screen.interactor.savedMeals.first?.items.first?.sourceId)
        #expect(saved.nutrients[.calories] == 250)
    }

    @Test("Test A Food Deleted Since It Was Logged Doesn't Come Back")
    func testDeletedFoodsStayDeleted() {
        let item = MealItemModel(
            itemId: "g", sourceType: .ingredient, sourceId: "gone", displayName: "Toast",
            amount: 50, unit: "g", resolvedGrams: 50, nutrients: [.calories: 100], isEstimate: true
        )
        #expect([item].newFoods(library: [], loggedIn: []).count == 1)
        #expect([item].newFoods(library: [], loggedIn: [meal(items: [item])]).isEmpty)
        #expect([item].newFoods(library: [FoodModel(ingredientId: "x", authorId: "user-1", name: "toast", nutrients: [:])], loggedIn: []).isEmpty)
        #expect([item.marked(asEstimate: false)].newFoods(library: [], loggedIn: []).isEmpty)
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
