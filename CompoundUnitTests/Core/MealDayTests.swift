//
//  MealDayTests.swift
//  CompoundUnitTests
//

import Testing
import Foundation
@testable import Compound

/// The Nutrition tab's rules, as the React Native app's `mealDay.test.ts` has them.
struct MealDayTests {

    private let calendar = Calendar.current

    /// Monday 21 September 2026.
    private func date(day: Int = 21, hour: Int, minute: Int = 0) throws -> Date {
        try #require(calendar.date(from: DateComponents(year: 2026, month: 9, day: day, hour: hour, minute: minute)))
    }

    private func item(_ name: String) -> MealItemModel {
        MealItemModel(
            itemId: name,
            sourceType: .ingredient,
            sourceId: name,
            displayName: name,
            amount: 100,
            unit: "g",
            resolvedGrams: 100,
            nutrients: NutrientMap([.calories: 100])
        )
    }

    private func meal(_ id: String, at date: Date, items: [String] = ["Oats"]) -> MealLogModel {
        MealLogModel(mealId: id, authorId: "user-1", dayKey: date.dayKey, date: date, items: items.map(item))
    }

    // MARK: - The figure

    @Test("Test The Figure Says What It Is")
    func testTheFigureSaysWhatItIs() {
        #expect(MealDay.figure(eaten: 0, target: 2000) == MealDay.Figure(kind: .toEat, calories: 2000))
        #expect(MealDay.figure(eaten: 1200, target: 2000) == MealDay.Figure(kind: .left, calories: 800))
        #expect(MealDay.figure(eaten: 2000, target: 2000) == MealDay.Figure(kind: .left, calories: 0))
        #expect(MealDay.figure(eaten: 2150, target: 2000) == MealDay.Figure(kind: .over, calories: 150))
        #expect(MealDay.figure(eaten: 900, target: nil) == MealDay.Figure(kind: .eaten, calories: 900))
        #expect(MealDay.figure(eaten: 900, target: 0).kind == .eaten)
    }

    @Test("Test A Target Is Met As It Reads")
    func testATargetIsMetAsItReads() {
        #expect(MealDay.isMet(149.6, target: 150))
        #expect(!MealDay.isMet(149.4, target: 150))
        #expect(!MealDay.isMet(0, target: 0))
    }

    // MARK: - A plate

    /// Three foods fit. A fourth gives up a line to say how many there are.
    @Test("Test A Plate Names What It Has Room For")
    func testAPlateNamesWhatItHasRoomFor() {
        let three = MealDay.foodsOnPlate(["A", "B", "C"].map(item))
        #expect(three.shown.map(\.displayName) == ["A", "B", "C"])
        #expect(three.more == 0)

        let four = MealDay.foodsOnPlate(["A", "B", "C", "D"].map(item))
        #expect(four.shown.map(\.displayName) == ["A", "B"])
        #expect(four.more == 2)
    }

    @Test("Test Energy Shares Add Up To The Meal")
    func testEnergySharesAddUpToTheMeal() {
        // 40, 40 and 90 kcal.
        let shares = MealDay.energyShares(protein: 10, carbs: 10, fat: 10)
        #expect(shares.count == 3)
        #expect(abs(shares.reduce(0, +) - 1) < 0.000_1)
        #expect(abs(shares[2] - 90.0 / 170) < 0.000_1)
        #expect(MealDay.energyShares(protein: 0, carbs: 0, fat: 0).isEmpty)
    }

    // MARK: - The same again

    @Test("Test Last Week's Next Meal Is Offered")
    func testLastWeeksNextMealIsOffered() throws {
        let meals = [
            meal("breakfast", at: try date(day: 14, hour: 8)),
            meal("lunch", at: try date(day: 14, hour: 13)),
            meal("eaten", at: try date(hour: 8, minute: 30))
        ]

        // At lunch it is logged now; before it, at the time it was eaten.
        let noon = try date(hour: 12)
        let atLunch = try #require(MealDay.mealToRepeat(meals, now: noon))
        #expect(atLunch.name == .lunch)
        #expect(atLunch.meal.mealId == "lunch")
        #expect(atLunch.time == noon)

        let early = try #require(MealDay.mealToRepeat(meals, now: try date(hour: 9)))
        #expect(early.time == (try date(hour: 13)))
    }

    /// More than two hours late, it isn't what comes next any more.
    @Test("Test A Meal Long Gone Is Not Offered")
    func testAMealLongGoneIsNotOffered() throws {
        let meals = [meal("breakfast", at: try date(day: 14, hour: 8))]

        #expect(MealDay.mealToRepeat(meals, now: try date(hour: 10)) != nil)
        #expect(MealDay.mealToRepeat(meals, now: try date(hour: 10, minute: 1)) == nil)
    }

    /// Each meal today stands for one of last week's.
    @Test("Test A Second Snack Is Still Offered")
    func testASecondSnackIsStillOffered() throws {
        let meals = [
            meal("first", at: try date(day: 14, hour: 16)),
            meal("second", at: try date(day: 14, hour: 22)),
            meal("eaten", at: try date(hour: 16, minute: 10))
        ]

        #expect(MealDay.mealToRepeat(meals, now: try date(hour: 21))?.meal.mealId == "second")
    }

    /// A day's total from Apple Health is not a meal, and neither is one with nothing in it.
    @Test("Test Imports And Empty Meals Are Not Offered")
    func testImportsAndEmptyMealsAreNotOffered() throws {
        let noon = try date(day: 14, hour: 12)
        let imported = meal(MealLogModel.healthKitMealId(dayKey: noon.dayKey), at: noon)

        #expect(MealDay.mealToRepeat([imported], now: try date(hour: 12)) == nil)
        #expect(MealDay.mealToRepeat([meal("empty", at: noon, items: [])], now: try date(hour: 12)) == nil)
    }

    @Test("Test A Copy Keeps Its Time On Another Day")
    func testACopyKeepsItsTimeOnAnotherDay() throws {
        let original = meal("original", at: try date(day: 14, hour: 13, minute: 20))

        let copy = original.copied(toDay: try date(hour: 0), authorId: "user-1")

        #expect(copy.date == (try date(hour: 13, minute: 20)))
        #expect(copy.dayKey == copy.date.dayKey)
        #expect(copy.mealId != original.mealId)
        #expect(copy.items == original.items)
    }

    // MARK: - The day's name

    @Test("Test The Title Says Which Day It Is")
    func testTheTitleSaysWhichDayItIs() throws {
        let now = try date(hour: 9)
        let english = Locale(identifier: "en_US")
        func title(day: Int) throws -> String {
            MealDay.title(of: try date(day: day, hour: 12), now: now, locale: english)
        }

        #expect(try title(day: 21) == "Monday")
        #expect(try title(day: 20) == "Yesterday")
        #expect(try title(day: 15) == "Tuesday")
        #expect(try title(day: 14) == "Sep 14")
        #expect(try title(day: 22) == "Sep 22")
        #expect(MealDay.title(of: now, now: now, locale: Locale(identifier: "es")) == "Lunes")
    }
}

/// The weeks the day rings turn through.
struct DayWeeksTests {

    private let calendar = Calendar.current

    private func today() throws -> Date {
        try #require(calendar.date(from: DateComponents(year: 2026, month: 9, day: 21, hour: 15)))
    }

    @Test("Test The First Page Ends Today")
    func testTheFirstPageEndsToday() throws {
        let days = DayWeeks.days(onPage: 0, today: try today())

        #expect(days.count == 7)
        #expect(days.last == calendar.startOfDay(for: try today()))
        #expect(days.first.map { calendar.component(.day, from: $0) } == 15)
    }

    @Test("Test Every Day Is On The Page That Shows It")
    func testEveryDayIsOnThePageThatShowsIt() throws {
        for page in -3...2 {
            for day in DayWeeks.days(onPage: page, today: try today()) {
                #expect(DayWeeks.page(of: day, today: try today()) == page)
            }
        }
    }

    /// The calendar reaches further than the strip does by itself.
    @Test("Test The Pages Stretch To The Day Picked")
    func testThePagesStretchToTheDayPicked() throws {
        let longAgo = try #require(calendar.date(byAdding: .day, value: -700, to: try today()))

        #expect(DayWeeks.pages(showing: try today(), today: try today()) == -DayWeeks.before...DayWeeks.after)
        #expect(DayWeeks.pages(showing: longAgo, today: try today()) == -100...DayWeeks.after)
    }
}
