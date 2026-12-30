//
//  TrayTests.swift
//  CompoundUnitTests
//

import Testing
import Foundation
@testable import Compound

/// What the meal logger offers, and what a tap does to the plate. The cases are the React Native app's
/// (`mobile/src/features/nutrition/tray.test.ts`).
struct TrayTests {

    private func item(_ name: String, _ amount: Double = 100, unit: String = "g", calories: Double? = nil, grams: Double? = nil) -> MealItemModel {
        MealItemModel(
            itemId: "\(name)-\(Int(amount))",
            sourceType: .ingredient,
            sourceId: name,
            displayName: name,
            amount: amount,
            unit: unit,
            resolvedGrams: grams ?? (unit == "g" ? amount : nil),
            resolvedMilliliters: nil,
            nutrients: [.calories: calories ?? amount]
        )
    }

    /// Days are counted back from the day the plate is for.
    private let today = Calendar.current.date(from: DateComponents(year: 2026, month: 12, day: 29, hour: 12))!

    private func meal(daysAgo: Int, hour: Int, _ items: MealItemModel...) -> MealLogModel {
        let calendar = Calendar.current
        let day = calendar.date(byAdding: .day, value: -daysAgo, to: today)!
        let date = calendar.date(bySettingHour: hour, minute: 0, second: 0, of: day)!
        return MealLogModel(mealId: "\(daysAgo)-\(hour)", authorId: "me", dayKey: date.dayKey, date: date, items: items)
    }

    private func names(_ items: [MealItemModel]) -> [String] { items.map(\.displayName) }

    private var logged: [MealLogModel] {
        [
            meal(daysAgo: 1, hour: 19, item("Rice", 300), item("Chicken")),
            meal(daysAgo: 2, hour: 19, item("Chicken"), item("Rice", 250)),
            meal(daysAgo: 3, hour: 19, item("Pasta"), item("Beef")),
            meal(daysAgo: 7, hour: 19, item("Salmon"), item("Potato")),
            meal(daysAgo: 8, hour: 19, item("Soup")),
            meal(daysAgo: 1, hour: 8, item("Oats"), item("Milk")),
            meal(daysAgo: 89, hour: 19, item("Pizza"), item("Salad")),
            meal(daysAgo: 0, hour: 18, item("Eggs"), item("Toast"))
        ]
    }

    // MARK: - What is usual

    @Test("Test Usual Meals Open On Last Weeks Then The Most Often Then The Newest")
    func testUsualMealsOrder() {
        let usual = Tray.usualMeals(logged, name: .dinner, before: today)

        #expect(usual.map { names($0.items) } == [["Salmon", "Potato"], ["Rice", "Chicken"], ["Pasta", "Beef"]])
        #expect(usual.map(\.times) == [1, 2, 1])
        // At the amounts last eaten.
        #expect(usual[1].items[0].amount == 300)
    }

    @Test("Test Other Meals Old Ones Todays And Single Foods Are Left Out")
    func testUsualMealsLeaveOut() {
        let all = Tray.usualMeals(logged, name: .dinner, before: today).flatMap { names($0.items) }

        for name in ["Oats", "Pizza", "Eggs", "Soup"] { #expect(!all.contains(name)) }
    }

    @Test("Test Usual Foods Are Ranked By How Many Meals They Were In")
    func testUsualFoodsRanking() {
        let more = logged + [meal(daysAgo: 9, hour: 19, item("Rice"), item("Rice"), item("Rice"))]

        let usual = Tray.usualFoods(more, name: .dinner, before: today)

        #expect(Array(usual.prefix(2)) == [item("Rice").foodKey, item("Chicken").foodKey])
    }

    @Test("Test A Meal Is Named By The Two With The Most Energy")
    func testAMealIsNamedByTheTwoWithTheMostEnergy() {
        let names = Tray.Names([item("Avocado", 60), item("Rice", 300), item("Chicken", 200)])

        #expect(names.first == "Rice")
        #expect(names.second == "Chicken")
        #expect(names.rest == ["Avocado"])
        #expect(Tray.Names([]).title.isEmpty)
    }

    // MARK: - The plate

    @Test("Test Each Food Is On The Plate Once")
    func testEachFoodOnce() {
        let once = Tray.onceEach([item("Rice", 100), item("Milk"), item("Rice", 50)])

        #expect(once.map(\.amount) == [150, 100])
        #expect(once[0].resolvedGrams == 150)
        #expect(once[0].calories == 150)
    }

    @Test("Test Another Unit Is Added By Its Weight")
    func testAnotherUnitIsAddedByItsWeight() {
        let slices = item("Bread", 2, unit: "slice", calories: 160, grams: 80)
        let together = Tray.onceEach([slices, item("Bread", 40, calories: 80)])

        #expect(together.map(\.amount) == [3])
        #expect(together[0].unit == "slice")
        #expect(together[0].resolvedGrams == 120)
        #expect(together[0].calories == 240)
        // The other, for one of nothing.
        #expect(Tray.onceEach([item("Bread", 0), slices]).map(\.amount) == [2])
        // Nothing says how they compare, so none is made up.
        #expect(Tray.onceEach([item("Bread", 1, unit: "loaf", calories: 900), item("Bread", 40)]).map(\.amount) == [1])
    }

    @Test("Test A Food Is Changed In Its Place")
    func testAFoodIsChangedInItsPlace() {
        let plate = Tray.put(item("Eggs"), on: Tray.put(item("Rice", 250), on: [item("Rice"), item("Milk")]))

        #expect(names(plate) == ["Rice", "Milk", "Eggs"])
        #expect(plate.map(\.amount) == [250, 100, 100])
        #expect(names(Tray.without(plate, item("Milk").foodKey)) == ["Rice", "Eggs"])
    }

    private var chicken: Tray.UsualMeal { Tray.UsualMeal(id: "chicken", items: [item("Rice", 300), item("Chicken", 200)], times: 1) }
    private var salmon: Tray.UsualMeal { Tray.UsualMeal(id: "salmon", items: [item("Rice", 200), item("Salmon", 180)], times: 1) }

    @Test("Test A Usual Meal Is Taken And Put Back")
    func testAUsualMealIsTakenAndPutBack() {
        let plate = Tray.taking(chicken, on: [item("Milk")], others: [chicken, salmon])

        #expect(names(plate) == ["Milk", "Rice", "Chicken"])
        // The foods of another meal are new items of this one.
        #expect(plate[0].itemId == "Milk-100")
        #expect(plate[1].itemId != "Rice-300")
        #expect(Tray.isTaken(chicken, on: plate))
        #expect(names(Tray.taking(chicken, on: plate, others: [chicken, salmon])) == ["Milk"])
    }

    @Test("Test One Usual Meal Makes Way For Another")
    func testOneUsualMealMakesWayForAnother() {
        let taken = Tray.taking(chicken, on: [item("Milk")], others: [chicken, salmon])
        let plate = Tray.taking(salmon, on: Tray.put(item("Rice", 350), on: taken), others: [chicken, salmon])

        #expect(names(plate) == ["Milk", "Rice", "Salmon"])
        #expect(plate.map(\.amount) == [100, 200, 180])
    }

    @Test("Test A Food Picked By Itself Keeps Its Amount")
    func testAFoodPickedByItselfKeepsItsAmount() {
        #expect(Tray.taking(chicken, on: [item("Rice", 50)], others: [chicken, salmon]).map(\.amount) == [50, 200])
    }

    // MARK: - Amounts

    private struct Nudge {
        let value: Double
        let unit: String
        let isUp: Bool
        let next: Double
    }

    @Test("Test Nudges Are Sized To The Amount")
    func testNudges() {
        let nudges = [
            Nudge(value: 200, unit: "g", isUp: true, next: 225), Nudge(value: 100, unit: "g", isUp: true, next: 125),
            Nudge(value: 100, unit: "g", isUp: false, next: 90), Nudge(value: 60, unit: "ml", isUp: true, next: 70),
            Nudge(value: 20, unit: "g", isUp: false, next: 19), Nudge(value: 5, unit: "g", isUp: true, next: 6),
            Nudge(value: 1, unit: "g", isUp: false, next: 0), Nudge(value: 0.4, unit: "g", isUp: false, next: 0),
            Nudge(value: 1, unit: "serving", isUp: true, next: 1.5), Nudge(value: 0.5, unit: "serving", isUp: false, next: 0),
            Nudge(value: 2, unit: "slice", isUp: true, next: 3)
        ]
        for nudge in nudges {
            #expect(Tray.nudged(nudge.value, unit: nudge.unit, isUp: nudge.isUp) == nudge.next, "\(nudge)")
        }
    }
}
