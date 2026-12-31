//
//  FoodItemQuickAddPresenterTests.swift
//  CompoundUnitTests
//
//  Created by Andrew Coyle on 21/09/2026.
//

import Testing
import Foundation
import SwiftUI
@testable import Compound

/// Quick Add: macros typed straight in, with no food behind them.
///
/// Every other way into the log scales a stored food per 100g. This one is absolute — what is
/// typed is what is stored — and it derives energy from the macros. That makes the arithmetic the
/// substance: Atwater factors and kilojoules.
@MainActor
struct FoodItemQuickAddPresenterTests {

    // MARK: - Doubles

    private final class Interactor: SpyGlobalInteractor, FoodItemQuickAddInteractor {
        var currentDietPlan: DietPlan?
        var meals: [MealLogModel] = []
        var userMeals: [MealLogModel] { meals }
        func getMeals(for dayKey: String) throws -> [MealLogModel] { meals.filter { $0.dayKey == dayKey } }
    }

    /// `dismissScreen()` is a `GlobalRouter` extension and cannot be observed.
    private final class Router: FoodItemQuickAddRouter {
        let router: AnyRouter = TestRouting.anyRouter
        private(set) var dialogs: [String] = []
        func showConfirmationDialog(title: String, subtitle: String?, buttons: (@Sendable () -> AnyView)?) { dialogs.append(title) }
    }

    /// Holds whatever the picker is handed back.
    private final class PickBox {
        var picked: [MealItemModel] = []
    }

    private struct Screen {
        let presenter: FoodItemQuickAddPresenter
        let interactor: Interactor
        let router: Router
        let box: PickBox
        let delegate: FoodItemQuickAddDelegate
    }

    /// Its own, so that one test's kilojoules aren't another's.
    private static var defaults: UserDefaults { UserDefaults(suiteName: UUID().uuidString) ?? .standard }

    private func makeScreen() -> Screen {
        let interactor = Interactor()
        let router = Router()
        let box = PickBox()
        return Screen(
            presenter: FoodItemQuickAddPresenter(interactor: interactor, router: router, defaults: Self.defaults),
            interactor: interactor,
            router: router,
            box: box,
            delegate: FoodItemQuickAddDelegate(onPick: { box.picked.append($0) })
        )
    }

    /// A screen with a name and macros filled in, ready to submit.
    private func filledScreen(
        name: String = "Leftovers",
        protein: Double? = 10,
        carbs: Double? = 20,
        fats: Double? = 5
    ) -> Screen {
        let screen = makeScreen()
        screen.presenter.quickAddName = name
        screen.presenter.proteinValue = protein
        screen.presenter.carbsValue = carbs
        screen.presenter.fatsValue = fats
        return screen
    }

    /// Log adds the typed macros and logs the plate; a second Log after a failed save logs again
    /// without adding them twice.
    @Test("Test Log Adds The Macros Once And Logs Each Time")
    func testLogAddsTheMacrosOnceAndLogsEachTime() {
        let screen = filledScreen()
        var logged = 0

        screen.presenter.onLogPressed(delegate: screen.delegate, onLog: { logged += 1 })
        screen.presenter.onLogPressed(delegate: screen.delegate, onLog: { logged += 1 })

        #expect(screen.box.picked.count == 1)
        #expect(logged == 2)
    }

    // MARK: - Deriving the energy

    /// Atwater: four per gram of protein and carbohydrate, nine for fat.
    @Test("Test Energy Is Derived From The Macros")
    func testEnergyIsDerivedFromTheMacros() {
        let screen = filledScreen(protein: 10, carbs: 20, fats: 5)

        // (10 * 4) + (20 * 4) + (5 * 9) = 165
        #expect(screen.presenter.computedTotalEnergy == 165)
    }

    /// Alcohol is seven per gram, and has no `NutrientKey` of its own, so the only place it can
    /// show up is the derived energy.
    @Test("Test Alcohol Contributes Seven Per Gram")
    func testAlcoholContributesSevenPerGram() {
        let screen = filledScreen(protein: 0, carbs: 0, fats: 0)
        screen.presenter.alcoholValue = 10

        #expect(screen.presenter.computedTotalEnergy == 70)
    }

    /// The footer shows the macro sum in the unit the energy field is set to.
    @Test("Test The Macro Sum Follows The Energy Unit")
    func testTheMacroSumFollowsTheEnergyUnit() {
        let screen = makeScreen()
        screen.presenter.proteinValue = 25

        #expect(screen.presenter.macroEnergyInSelectedUnit == 100)
        screen.presenter.unitOfEnergy = .kjoule
        #expect(screen.presenter.macroEnergyInSelectedUnit == 418)
    }

    @Test("Test Energy Is Zero With Nothing Entered")
    func testEnergyIsZeroWithNothingEntered() {
        let screen = makeScreen()

        #expect(screen.presenter.computedTotalEnergy == 0)
        #expect(screen.presenter.resolvedCalories == 0)
    }

    // MARK: - Resolving the energy actually stored

    /// A figure read off a label beats the macro sum. Rounding in the macros should not overrule
    /// someone who knows what the packet says.
    @Test("Test A Typed Energy Wins Over The Macro Sum")
    func testATypedEnergyWinsOverTheMacroSum() {
        let screen = filledScreen(protein: 10, carbs: 20, fats: 5)
        screen.presenter.energyValue = 200

        #expect(screen.presenter.computedTotalEnergy == 165)
        #expect(screen.presenter.resolvedCalories == 200)
    }

    /// The log stores kilocalories, so a figure typed in kilojoules is converted on the way in.
    @Test("Test A Typed Energy In Kilojoules Is Converted")
    func testATypedEnergyInKilojoulesIsConverted() {
        let screen = filledScreen()
        screen.presenter.energyValue = 418.4
        screen.presenter.unitOfEnergy = .kjoule

        #expect(abs(screen.presenter.resolvedCalories - 100) < 0.0001)
    }

    /// Zero is not a figure the user meant to assert, so it falls back to the macros rather than
    /// storing an entry with no energy in it.
    @Test("Test A Zero Energy Falls Back To The Macros")
    func testAZeroEnergyFallsBackToTheMacros() {
        let screen = filledScreen(protein: 10, carbs: 0, fats: 0)
        screen.presenter.energyValue = 0

        #expect(screen.presenter.resolvedCalories == 40)
    }

    @Test("Test Alcohol Is Kept Beside A Typed Energy")
    func testAlcoholIsKeptBesideATypedEnergy() {
        let screen = filledScreen(protein: nil, carbs: nil, fats: nil)
        screen.presenter.alcoholValue = 10
        screen.presenter.energyValue = 90
        screen.presenter.onQuickAddPressed(delegate: screen.delegate)

        #expect(screen.box.picked.first?.calories == 90)
        #expect(screen.box.picked.first?.nutrients[.alcohol] == 10)
    }

    // MARK: - What can be submitted

    @Test("Test Nothing Can Be Submitted Without Any Energy")
    func testNothingCanBeSubmittedWithoutAnyEnergy() {
        let screen = filledScreen(protein: nil, carbs: nil, fats: nil)

        #expect(!screen.presenter.canSubmit)
    }

    @Test("Test A Named Entry With Energy Can Be Submitted")
    func testANamedEntryWithEnergyCanBeSubmitted() {
        let screen = filledScreen()

        #expect(screen.presenter.canSubmit)
    }

    /// The guard is on the action too, not only on the button's disabled state.
    @Test("Test Submitting An Incomplete Entry Does Nothing")
    func testSubmittingAnIncompleteEntryDoesNothing() {
        let screen = filledScreen(protein: nil, carbs: nil, fats: nil)

        screen.presenter.onQuickAddPressed(delegate: screen.delegate)

        #expect(screen.box.picked.isEmpty)
    }

    /// Another day at a given hour, in the calendar the presenter reads.
    private func date(daysAgo: Int, hour: Int) -> Date {
        let day = Calendar.current.date(byAdding: .day, value: -daysAgo, to: .now) ?? .now
        return Calendar.current.date(bySettingHour: hour, minute: 0, second: 0, of: day) ?? day
    }

    private func meal(_ calories: Double, name: String = "Food", daysAgo: Int, hour: Int = 13) -> MealLogModel {
        let date = date(daysAgo: daysAgo, hour: hour)
        let item = MealItemModel(
            itemId: UUID().uuidString, sourceType: .quickAdd, sourceId: UUID().uuidString, displayName: name,
            amount: 1, unit: "serving", resolvedGrams: nil, resolvedMilliliters: nil, nutrients: [.calories: calories]
        )
        return MealLogModel(authorId: "user-1", dayKey: date.dayKey, date: date, items: [item])
    }

    @Test("Test Without A Name It Is Called After Its Meal")
    func testWithoutAName() {
        let screen = filledScreen(name: "   ")
        var delegate = screen.delegate
        delegate.plateDate = date(daysAgo: 1, hour: 13)
        screen.presenter.onQuickAddPressed(delegate: delegate)
        #expect(screen.box.picked.first?.displayName == MealName.lunch.title)
    }

    // MARK: - What it can start from

    @Test("Test The Sizes Are One's Own Meals At That Time")
    func testTheSizes() {
        let lunches = [400.0, 500, 600, 700, 800].enumerated().map { meal($0.element, daysAgo: $0.offset + 2) }
        let dinner = meal(2_000, daysAgo: 3, hour: 19)
        let history = QuickAddHistory(meals: lunches + [dinner], at: date(daysAgo: 1, hour: 13))
        #expect(history.sizes.map(\.calories) == [440, 500, 600, 760])
        #expect(history.biggest == 800)

        #expect(QuickAddHistory(meals: Array(lunches.prefix(4)), at: date(daysAgo: 1, hour: 13)).sizes.isEmpty)
        let same = (2..<8).map { meal(600, daysAgo: $0) }
        #expect(QuickAddHistory(meals: same, at: date(daysAgo: 1, hour: 13)).sizes.map(\.calories) == [600])
    }

    @Test("Test The Same Lunch Again Is One Tap")
    func testTheSameLunchAgain() throws {
        let screen = makeScreen()
        screen.interactor.meals = [
            meal(600, name: "Work canteen", daysAgo: 9), meal(650, name: "work canteen", daysAgo: 2),
            meal(900, name: "Pub", daysAgo: 3), meal(500, name: MealName.lunch.title, daysAgo: 4), meal(500, name: MealName.lunch.title, daysAgo: 5)
        ]
        var delegate = screen.delegate
        delegate.plateDate = date(daysAgo: 1, hour: 13)
        screen.presenter.onViewAppear(delegate: delegate)

        let again = try #require(screen.presenter.repeats.first)
        #expect(screen.presenter.repeats.count == 1)
        #expect(again.times == 2)
        screen.presenter.onRepeatPressed(again)
        #expect(screen.presenter.resolvedCalories == 650)
        #expect(screen.presenter.quickAddName == "work canteen")
    }

    @Test("Test A Drink Is A Pour, And Again Is Another")
    func testADrink() {
        let screen = makeScreen()
        screen.presenter.onDrinkPressed(.wine)
        screen.presenter.onDrinkPressed(.wine)
        #expect(screen.presenter.resolvedCalories == 250)
        #expect(screen.presenter.alcoholValue == 28)
        #expect(!screen.presenter.macrosDisagree)
        screen.presenter.onDrinkPressed(.beer)
        #expect(screen.presenter.resolvedCalories == 153)
        #expect(screen.presenter.mealName(delegate: screen.delegate) == QuickDrink.beer.title)
    }

    @Test("Test Only An Empty Day Gone By Can Be Put Down Whole")
    func testAWholeDay() {
        let screen = makeScreen()
        var delegate = screen.delegate
        #expect(!screen.presenter.canBeWholeDay(delegate: delegate))
        delegate.plateDate = date(daysAgo: 1, hour: 13)
        #expect(screen.presenter.canBeWholeDay(delegate: delegate))

        screen.presenter.onWholeDayChanged(true)
        screen.presenter.onEnergyChanged(5_500)
        screen.presenter.onQuickAddPressed(delegate: delegate)
        #expect(screen.router.dialogs.isEmpty)
        #expect(screen.box.picked.first?.displayName == String(localized: "Whole Day"))

        screen.interactor.meals = [meal(300, daysAgo: 1)]
        #expect(!screen.presenter.canBeWholeDay(delegate: delegate))
    }

    @Test("Test A Zero Too Many Is Asked About")
    func testAZeroTooMany() {
        let screen = makeScreen()
        screen.interactor.meals = (2..<8).map { meal(700, daysAgo: $0) }
        var delegate = screen.delegate
        delegate.plateDate = date(daysAgo: 1, hour: 13)
        screen.presenter.onViewAppear(delegate: delegate)
        screen.presenter.onEnergyChanged(6_500)

        screen.presenter.onQuickAddPressed(delegate: delegate)

        #expect(screen.router.dialogs.count == 1)
        #expect(screen.box.picked.isEmpty)
        #expect(screen.presenter.withoutAZero == 650)
    }

    @Test("Test Kilojoules Are Still There Next Time")
    func testKilojoulesAreRemembered() throws {
        let defaults = try #require(UserDefaults(suiteName: UUID().uuidString))
        let first = FoodItemQuickAddPresenter(interactor: Interactor(), router: Router(), defaults: defaults)
        first.onEnergyUnitPressed(.kjoule)
        #expect(FoodItemQuickAddPresenter(interactor: Interactor(), router: Router(), defaults: defaults).unitOfEnergy == .kjoule)
    }

    // MARK: - Setting it

    @Test("Test The Keypad Sets What Was Tapped, And Nothing Clears It")
    func testKeypad() {
        let screen = makeScreen()
        screen.presenter.onFieldPressed(.protein)
        screen.presenter.typing?.press(.digit(3))
        screen.presenter.typing?.press(.digit(0))
        screen.presenter.onTypedPressed()
        #expect(screen.presenter.proteinValue == 30)
        #expect(screen.presenter.energyShown == 120)

        screen.presenter.onFieldPressed(.protein)
        screen.presenter.typing?.press(.digit(0))
        screen.presenter.onTypedPressed()
        #expect(screen.presenter.proteinValue == nil)
    }

    @Test("Test Another Unit Keeps The Same Energy")
    func testUnitKeepsTheEnergy() {
        let screen = makeScreen()
        screen.presenter.onEnergyChanged(500)
        screen.presenter.onEnergyUnitPressed(.kjoule)
        #expect(screen.presenter.energyValue == 2_092)
        #expect(abs(screen.presenter.resolvedCalories - 500) < 0.0001)
    }

    @Test("Test Macros That Say Something Else Can Be Used Instead")
    func testMacrosDisagree() {
        let screen = filledScreen(protein: 10, carbs: 20, fats: 5)
        #expect(!screen.presenter.macrosDisagree)
        screen.presenter.onEnergyChanged(400)
        #expect(screen.presenter.macrosDisagree)
        screen.presenter.onUseMacrosPressed()
        #expect(screen.presenter.resolvedCalories == 165)
    }

    @Test("Test The Day Counts The Plate And This")
    func testTheDay() {
        let screen = filledScreen(protein: 10, carbs: 20, fats: 5)
        var delegate = screen.delegate
        delegate.plate = [FoodModel(name: "Oats", nutrients: NutrientMap([.calories: 380])).mealItem(amount: 100)]
        let day = screen.presenter.dayLeft(delegate: delegate)
        #expect(day.before.calories == 380)
        #expect(day.adding.calories == 165)
    }

    // MARK: - Handing the item back to the picker

    @Test("Test Quick Add Hands The Item To The Picker")
    func testQuickAddHandsTheItemToThePicker() {
        let screen = filledScreen(name: "  Leftovers  ")

        screen.presenter.onQuickAddPressed(delegate: screen.delegate)

        let item = screen.box.picked.first
        #expect(item?.displayName == "Leftovers")
        #expect(item?.sourceType == .quickAdd)
        #expect(screen.interactor.trackedEventNames.contains("FoodItemQuickAddView_QuickAdd"))
        #expect(screen.interactor.playedHaptics.map { "\($0)" } == ["success"])
    }

    /// There is no food behind the item and no weight to scale by, so it is one serving and its
    /// nutrients are absolute. A `resolvedGrams` here would invite something downstream to scale
    /// figures that are already final.
    @Test("Test A Quick Add Item Is One Unscaled Serving")
    func testAQuickAddItemIsOneUnscaledServing() {
        let screen = filledScreen(protein: 10, carbs: 20, fats: 5)

        screen.presenter.onQuickAddPressed(delegate: screen.delegate)

        let item = screen.box.picked.first
        #expect(item?.amount == 1)
        #expect(item?.unit == "serving")
        #expect(item?.resolvedGrams == nil)
        #expect(item?.resolvedMilliliters == nil)
        #expect(item?.nutrients[.calories] == 165)
    }

    @Test("Test The Macros Are Stored In Grams")
    func testTheMacrosAreStoredInGrams() {
        let screen = filledScreen(protein: 10, carbs: 20, fats: 5)

        screen.presenter.onQuickAddPressed(delegate: screen.delegate)

        let item = screen.box.picked.first
        #expect(item?.nutrients[.protein] == 10)
        #expect(item?.nutrients[.carbs] == 20)
        #expect(item?.nutrients[.fatTotal] == 5)
    }

    /// A macro nobody entered is absent, not zero — the same rule the food form follows.
    @Test("Test Macros Left Blank Are Absent Not Zero")
    func testMacrosLeftBlankAreAbsentNotZero() {
        let screen = filledScreen(protein: 10, carbs: nil, fats: nil)

        screen.presenter.onQuickAddPressed(delegate: screen.delegate)

        let item = screen.box.picked.first
        #expect(item?.nutrients[.protein] == 10)
        #expect(item?.nutrients[.carbs] == nil)
        #expect(item?.nutrients[.fatTotal] == nil)
    }
}
