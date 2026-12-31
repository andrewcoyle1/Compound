//
//  AddMealPresenterTests+Figures.swift
//  CompoundUnitTests
//

import Testing
import Foundation
@testable import Compound

/// What the meal logger's foot says of the day, and the sheet of every nutrient.
extension AddMealPresenterTests {

    // MARK: - The day

    /// The foot says what the day has left with the plate counted, once.
    @Test("Test The Figure Counts The Day And The Plate")
    func testTheFigureCountsTheDayAndThePlate() {
        let plate = meal(id: "meal-1", items: [item(id: "a", calories: 500, protein: 30)])
        let earlier = meal(id: "meal-0", items: [item(id: "b", calories: 300, protein: 20)])
        let screen = makeScreen(meal: plate, plan: plan(days: weekOfTargets), dayMeals: [earlier, plate])

        // Monday's target is 2,000.
        #expect(screen.presenter.figure.calories == 1200)
        #expect(screen.presenter.eaten.protein == 20)
        #expect(screen.presenter.adding.protein == 30)
    }

    /// The plan's days are indexed Monday-first, and the calendar's weekday is Sunday-first.
    @Test("Test Each Weekday Reads Its Own Target")
    func testEachWeekdayReadsItsOwnTarget() {
        for offset in 0..<7 {
            let day = Calendar.current.date(byAdding: .day, value: offset, to: monday)!
            let screen = makeScreen(meal: meal(date: day, items: []), plan: plan(days: weekOfTargets))

            #expect(screen.presenter.dailyTarget?.calories == 2000 + Double(offset))
        }
    }

    /// No targets are made up: without a plan, or a day in it, the foot says what was eaten.
    @Test("Test Without A Target The Figure Is What Was Eaten")
    func testWithoutATargetTheFigureIsWhatWasEaten() {
        let plate = meal(items: [item(id: "a", calories: 500)])

        for screen in [makeScreen(meal: plate), makeScreen(meal: plate, plan: plan(days: []))] {
            #expect(screen.presenter.dailyTarget == nil)
            #expect(screen.presenter.figure.kind == .eaten)
            #expect(screen.presenter.figure.calories == 500)
        }
    }

    // MARK: - Nutrient breakdown

    /// A nutrient the food's source never recorded is left out rather than printed as zero — a
    /// food with no iron figure is not a food containing no iron.
    @Test("Test Unrecorded Nutrients Are Left Out")
    func testUnrecordedNutrientsAreLeftOut() {
        let screen = makeScreen(meal: meal(items: [
            item(id: "a", nutrients: NutrientMap([.calories: 100, .ironMg: 2.5]))
        ]))

        let minerals = screen.presenter.breakdown(for: .minerals)

        #expect(minerals.map(\.key) == [.ironMg])
        #expect(minerals.first?.value == 2.5)
    }

    /// A category with nothing recorded yields nothing, and the view says so in words.
    @Test("Test A Category With Nothing Recorded Is Empty")
    func testACategoryWithNothingRecordedIsEmpty() {
        let screen = makeScreen(meal: meal(items: [item(id: "a", calories: 100)]))

        #expect(screen.presenter.breakdown(for: .vitamins).isEmpty)
    }

    /// At day scope the breakdown adds the day's other meals, which is the only way to reach
    /// micronutrients — the stored daily total carries the four macros alone.
    @Test("Test Day Scope Adds Other Meals Micronutrients")
    func testDayScopeAddsOtherMealsMicronutrients() {
        let plate = meal(id: "meal-1", items: [item(id: "a", nutrients: NutrientMap([.ironMg: 2]))])
        let earlier = meal(id: "meal-0", items: [item(id: "b", nutrients: NutrientMap([.ironMg: 3]))])
        let screen = makeScreen(meal: plate, dayMeals: [earlier])
        screen.presenter.nutritionScope = .day

        #expect(screen.presenter.breakdown(for: .minerals).first?.value == 5)
    }

    /// The plate is not counted twice when the day's meals already include it.
    @Test("Test The Plate Is Not Double Counted At Day Scope")
    func testThePlateIsNotDoubleCountedAtDayScope() {
        let plate = meal(id: "meal-1", items: [item(id: "a", nutrients: NutrientMap([.ironMg: 2]))])
        let screen = makeScreen(meal: plate, dayMeals: [plate])
        screen.presenter.nutritionScope = .day

        #expect(screen.presenter.breakdown(for: .minerals).first?.value == 2)
    }

    // MARK: - Formatting

    /// Calories are whole — a tenth of a kilocalorie is noise.
    @Test("Test Calories Are Printed Whole")
    func testCaloriesArePrintedWhole() {
        let screen = makeScreen()
        let amount = AddMealPresenter.NutrientAmount(key: .calories, value: 499.6)

        #expect(screen.presenter.formatted(amount) == "500 kcal")
    }

    /// Below ten, a tenth of a gram is a meaningful share of the amount, so it is kept.
    ///
    /// The value is one a `Double` holds exactly enough to round predictably — 2.45 is stored
    /// just under its decimal and formats as 2.4, which is the formatter being right about the
    /// number it was given rather than the rule being wrong.
    @Test("Test Small Amounts Keep A Decimal")
    func testSmallAmountsKeepADecimal() {
        let screen = makeScreen()
        let amount = AddMealPresenter.NutrientAmount(key: .protein, value: 3.7)

        #expect(screen.presenter.formatted(amount).hasPrefix("3.7"))
    }

    /// Above ten it is not, so it is dropped.
    @Test("Test Large Amounts Drop The Decimal")
    func testLargeAmountsDropTheDecimal() {
        let screen = makeScreen()
        let amount = AddMealPresenter.NutrientAmount(key: .protein, value: 24.6)

        #expect(screen.presenter.formatted(amount).hasPrefix("25"))
    }
}
