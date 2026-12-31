//
//  FoodAmountTests.swift
//  CompoundUnitTests
//

import Testing
import Foundation
@testable import Compound

/// How an amount of food is read, set and written, and what it leaves of the day.
struct FoodAmountTests {

    /// 50 g an egg, 140 kcal per 100 g.
    private func egg(calories: Double = 140) -> FoodModel {
        FoodModel(
            ingredientId: "egg", authorId: "me", name: "Egg", nutrients: [.calories: calories],
            servingWeight: 50, portionSize: 1, portionName: "egg"
        )
    }

    private var piece: ServingUnit { ServingUnit(name: "egg", grams: 50) }

    // MARK: - Units

    @Test("Test Another Unit Is The Same Food")
    func testAnotherUnitIsTheSameFood() {
        var edit = AmountEdit(item: egg().mealItem(amount: 100), food: egg(), usual: nil)
        #expect(edit.choices == [.base("g"), .ounces, .serving("egg")])

        edit.count(as: .serving("egg"))
        #expect(edit.value == 2)
        #expect(edit.item.unit == "egg")
        #expect(edit.item.calories == 140)

        edit.count(as: .base("g"))
        #expect(edit.value == 100)
    }

    /// Older versions of the app read grams and milliliters, so ounces are only a way of reading them.
    @Test("Test Ounces Are Stored As Grams")
    func testOuncesAreStoredAsGrams() {
        var edit = AmountEdit(item: egg().mealItem(amount: 100), food: egg(), usual: nil)
        edit.count(as: .ounces)
        #expect(edit.shownUnit == "oz")
        edit.show(4)

        #expect(edit.item.unit == "g")
        #expect(abs(edit.item.amount - 113.4) < 0.01)
        #expect(edit.figure == "4")
    }

    /// The food's figures were changed after the meal was logged. The meal keeps the ones it had.
    @Test("Test A Logged Food Keeps Its Figures In Any Unit")
    func testALoggedFoodKeepsItsFigures() {
        let logged = egg(calories: 200).mealItem(amount: 100)
        var edit = AmountEdit(item: logged, food: egg(), usual: nil)
        edit.count(as: .serving("egg"))
        #expect(edit.item.calories == 200)
        #expect(edit.item.itemId == logged.itemId)
    }

    @Test("Test It Carries On From A Changed Amount")
    func testItCarriesOn() {
        let logged = egg().mealItem(amount: 100)
        let edit = AmountEdit(item: logged, food: egg(), usual: nil, current: egg().mealItem(amount: 3, unit: piece))
        #expect(edit.value == 3)
        #expect(edit.unitName == "egg")
        #expect(edit.original == logged)
    }

    // MARK: - The ruler

    @Test("Test The Ruler Fits The Food")
    func testTheRulerFitsTheFood() {
        let grams = AmountEdit(item: egg().mealItem(amount: 100), food: egg(), usual: nil)
        #expect(grams.scale(around: [9]).step == 1)
        #expect(grams.scale(around: [180]).step == 5)
        #expect(grams.scale(around: [2_300]).range.upperBound == 6_000)
        let eggs = AmountEdit(item: egg().mealItem(amount: 2, unit: piece), food: egg(), usual: nil)
        #expect(eggs.scale(around: [2]).step == 0.5)
    }

    @Test("Test Halves And Thirds Are Written As Such")
    func testParts() {
        let locale = Locale(identifier: "en_US")
        #expect(AmountFigure.text(1.5, isInParts: true, locale: locale) == "1½")
        #expect(AmountFigure.text(1 / 3, isInParts: true, locale: locale) == "⅓")
        #expect(AmountFigure.text(2, isInParts: true, locale: locale) == "2")
        #expect(AmountFigure.text(37.5, isInParts: false, locale: locale) == "37.5")
    }

    // MARK: - What is usual

    private func meal(_ id: String, daysAgo: Double, amount: Double, now: Date) -> MealLogModel {
        let date = now.addingTimeInterval(-daysAgo * 86_400)
        return MealLogModel(mealId: id, authorId: "me", dayKey: date.dayKey, date: date, items: [egg().mealItem(amount: amount)])
    }

    @Test("Test The Amount Logged Most Often Is Usual")
    func testUsualAmount() throws {
        let now = Date(timeIntervalSince1970: 1_800_000_000)
        let meals = [
            meal("a", daysAgo: 1, amount: 60, now: now),
            meal("b", daysAgo: 2, amount: 100, now: now),
            meal("c", daysAgo: 3, amount: 100, now: now),
            meal("old", daysAgo: 90, amount: 60, now: now)
        ]
        let key = egg().mealItem(amount: 1).foodKey

        let usual = try #require(Tray.usualAmount(of: key, in: meals, before: now))
        #expect(usual.item.amount == 100)
        #expect(usual.isHabit)

        // Without the meal it is asked for, both were logged once: the newest, and not a habit.
        let other = try #require(Tray.usualAmount(of: key, in: meals, before: now, except: "b"))
        #expect(other.item.amount == 60)
        #expect(!other.isHabit)
    }

    // MARK: - The day

    private let target = DailyMacroTarget(calories: 2_000, proteinGrams: 150, carbGrams: 200, fatGrams: 60)

    @Test("Test What The Day Has Left")
    func testWhatIsLeft() {
        let day = DayLeft(moment: .today, before: .init(calories: 600, protein: 60), adding: .init(calories: 400, protein: 40), target: target)
        #expect(day.energy.figure == 1_000.formatted())
        #expect(day.protein?.figure == "50")
        #expect(day.shares?.before == 0.3)
        #expect(day.shares?.adding == 0.2)
    }

    @Test("Test Past The Target The Bar Is Full")
    func testPastTheTarget() {
        let day = DayLeft(moment: .afterThis, before: .init(calories: 1_900), adding: .init(calories: 600), target: target)
        #expect(day.energy.figure == "500")
        #expect(day.shares.map { $0.before + $0.adding } == 1)
    }

    @Test("Test Without A Plan It Says What Was Eaten")
    func testWithoutAPlan() {
        let day = DayLeft(moment: .today, before: .init(calories: 600, protein: 60), adding: .init(calories: 100, protein: 5), target: nil)
        #expect(day.energy.figure == "700")
        #expect(day.shares == nil)
        #expect(day.amountMeetingProtein(amount: 100) == nil)
    }

    @Test("Test The Amount That Meets The Protein, When It Is A Sensible One")
    func testAmountMeetingProtein() {
        let near = DayLeft(moment: .afterThis, before: .init(protein: 100), adding: .init(protein: 40), target: target)
        #expect(near.amountMeetingProtein(amount: 100) == 125)
        let far = DayLeft(moment: .afterThis, before: .init(), adding: .init(protein: 2), target: target)
        #expect(far.amountMeetingProtein(amount: 100) == nil)
        let met = DayLeft(moment: .afterThis, before: .init(protein: 160), adding: .init(protein: 40), target: target)
        #expect(met.amountMeetingProtein(amount: 100) == nil)
    }
}
