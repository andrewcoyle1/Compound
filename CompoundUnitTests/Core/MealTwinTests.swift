//
//  MealTwinTests.swift
//  CompoundUnitTests
//

import Testing
import Foundation
@testable import Compound

struct MealTwinTests {
    private let noon = Date(timeIntervalSince1970: 1_000_000)

    private func meal(_ id: String, after minutes: Double, foods: [(String, Double)], quick: Bool = false) -> MealLogModel {
        let date = noon.addingTimeInterval(minutes * 60)
        let items = foods.enumerated().map { index, food in
            MealItemModel(
                itemId: "\(id)-\(index)",
                sourceType: quick ? .quickAdd : .ingredient,
                sourceId: quick ? id : food.0,
                displayName: food.0,
                amount: 100,
                unit: "g",
                nutrients: [.calories: food.1]
            )
        }
        return MealLogModel(mealId: id, authorId: "me", dayKey: date.dayKey, date: date, items: items)
    }

    @Test("Test The Same Foods Minutes Apart Are Asked About, And The Copy Goes")
    func testSameFoods() {
        let first = meal("one", after: 0, foods: [("Rice", 200), ("Egg", 80)])
        let copy = meal("two", after: 5, foods: [("Egg", 80), ("Rice", 200)])

        let twins = MealTwin.all(in: [copy, first])

        #expect(twins.count == 1)
        #expect(twins.first?.kind == .sameFoods)
        #expect(twins.first?.extra.mealId == "two")
    }

    @Test("Test The Same Snack An Hour Later Is Not A Copy")
    func testLaterIsNotACopy() {
        let meals = [meal("one", after: 0, foods: [("Egg", 80)]), meal("two", after: 60, foods: [("Egg", 80)])]
        #expect(MealTwin.all(in: meals).isEmpty)
    }

    @Test("Test A Quick Add Is The One To Go, Whichever Came First", arguments: [0.0, 40.0])
    func testQuickAdd(minutes: Double) {
        let guess = meal("guess", after: minutes, foods: [("Lunch", 600)], quick: true)
        let real = meal("real", after: 20, foods: [("Rice", 300), ("Chicken", 340)])

        let twins = MealTwin.all(in: [guess, real])

        #expect(twins.first?.kind == .quickAdd)
        #expect(twins.first?.extra.mealId == "guess")
    }

    @Test("Test A Quick Add Of Something Else Is Left Alone")
    func testAnotherQuickAdd() {
        let coffee = meal("coffee", after: 0, foods: [("Coffee", 120)], quick: true)
        let lunch = meal("lunch", after: 20, foods: [("Rice", 640)])
        #expect(MealTwin.all(in: [coffee, lunch]).isEmpty)
    }
}
