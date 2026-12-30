//
//  AmountEditTests.swift
//  CompoundUnitTests
//

import Testing
import Foundation
@testable import Compound

/// How much of a food was eaten, while it is being changed.
struct AmountEditTests {

    /// 50 g a slice, 200 kcal per 100 g.
    private let bread = FoodModel(
        ingredientId: "bread",
        authorId: "me",
        name: "Bread",
        nutrients: [.calories: 200],
        servingWeight: 50,
        portionSize: 1,
        portionName: "slice"
    )

    private var slice: ServingUnit { ServingUnit(name: "slice", grams: 50) }

    @Test("Test Typing Through Nothing Loses Nothing")
    func testTypingThroughNothingLosesNothing() {
        var edit = AmountEdit(item: bread.mealItem(amount: 100), food: bread, usual: nil)

        edit.type("")
        #expect(edit.value == 0)
        edit.type("150")

        #expect(edit.item.resolvedGrams == 150)
        #expect(edit.item.calories == 300)
        #expect(edit.item.itemId == edit.original.itemId)
    }

    @Test("Test Another Unit Starts At One And Grams At The Same Quantity")
    func testAnotherUnit() {
        var edit = AmountEdit(item: bread.mealItem(amount: 2, unit: slice), food: bread, usual: nil)
        #expect(edit.unitName == "slice")

        edit.count(in: "g")
        #expect(edit.text == "100")
        #expect(edit.item.unit == "g")
        #expect(edit.item.calories == 200)

        edit.count(in: "slice")
        #expect(edit.value == 1)
        // Back in its own unit it is the food that was there, scaled.
        #expect(edit.item.calories == 100)
    }

    @Test("Test The Usual Amount Is One Tap Away")
    func testTheUsualAmount() {
        var edit = AmountEdit(item: bread.mealItem(amount: 30), food: bread, usual: bread.mealItem(amount: 2, unit: slice))
        #expect(!edit.isUsual)

        edit.useUsual()

        #expect(edit.isUsual)
        #expect(edit.unitName == "slice")
        #expect(edit.text == "2")
    }

    /// 3 of a unit the food has since lost are not 3 g.
    @Test("Test A Lost Unit Is All It Can Be Counted In")
    func testALostUnit() {
        let loaves = bread.mealItem(amount: 3, unit: ServingUnit(name: "loaf", grams: 500))
        var edit = AmountEdit(item: loaves, food: bread, usual: nil)
        #expect(edit.units.isEmpty)
        #expect(edit.unitName == "loaf")

        edit.nudge(isUp: true)

        #expect(edit.item.amount == 4)
        #expect(edit.item.resolvedGrams == 2000)
    }

    /// An estimate has no food behind it: its own figures scale.
    @Test("Test An Item Without A Food Is Scaled")
    func testAnItemWithoutAFood() {
        var edit = AmountEdit(item: bread.mealItem(amount: 100), food: nil, usual: nil)

        edit.nudge(isUp: true)

        #expect(edit.text == "125")
        #expect(edit.item.calories == 250)
        #expect(edit.isUsual)
    }
}
