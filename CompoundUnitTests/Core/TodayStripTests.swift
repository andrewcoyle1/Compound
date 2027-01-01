//
//  TodayStripTests.swift
//  CompoundUnitTests
//

import Testing
import Foundation
@testable import Compound

/// How the day's moments fit along the top of Today.
struct TodayStripTests {

    private func at(_ hour: Int, _ minute: Int = 0) -> Date {
        Calendar.current.date(from: DateComponents(year: 2026, month: 12, day: 26, hour: hour, minute: minute)) ?? .distantPast
    }

    private func meal(_ hour: Int, _ minute: Int = 0) -> TodayMoment {
        let date = at(hour, minute)
        let log = MealLogModel(mealId: "meal\(hour)", authorId: "me", dayKey: date.dayKey, date: date, items: [.mock])
        return TodayMoment(id: log.mealId, kind: .meal(log), isDone: true, time: date)
    }

    private func next(_ name: MealName) -> TodayMoment {
        TodayMoment(id: name.rawValue, kind: .nextMeal(name, isLast: name == .dinner))
    }

    private let weighIn = TodayMoment(id: "weighIn", kind: .weighIn, isDone: true)
    private let trained = TodayMoment(id: "workout", kind: .workout, isDone: true)
    private let workout = TodayMoment(id: "workout", kind: .workout)
    private let steps = TodayMoment(id: "steps", kind: .steps, isDone: true, fraction: 1)

    private func stacks(_ strip: TodayStrip) -> [[String]] {
        strip.stacks.map { $0.moments.map(\.id) }
    }

    /// As many as take a place of their own.
    private func circles(_ strip: TodayStrip) -> Int {
        strip.moments.count - strip.stacks.reduce(0) { $0 + $1.moments.count - 1 }
    }

    @Test("Test Six Fit As They Are")
    func testSixFit() {
        let all = [weighIn, meal(8), meal(9), workout, next(.dinner), steps]
        let strip = TodayStrip(all)
        #expect(strip.moments == all)
        #expect(strip.stacks.isEmpty)
        #expect(TodayStrip([]).moments.isEmpty)
    }

    @Test("Test From Seven, Meals In A Row Share A Circle, But Not Across A Weigh-In")
    func testMealsInARow() {
        let all = [meal(1), weighIn, meal(9), meal(13), workout, next(.dinner), steps]
        let strip = TodayStrip(all)
        #expect(strip.moments == all)
        #expect(stacks(strip) == [["meal9", "meal13"]])
        #expect(strip.stacks.first?.name == "2 meals")
        #expect(circles(strip) == 6)
    }

    @Test("Test The Earliest Finished Are Stacked When That Is Not Enough")
    func testEarliest() {
        let strip = TodayStrip([weighIn, meal(7), trained, meal(9), TodayMoment(id: "rest", kind: .rest, isDone: true), meal(13), next(.dinner), steps])
        #expect(stacks(strip) == [["weighIn", "meal7", "workout"]])
        #expect(strip.stacks.first?.name == "3 done")
        #expect(circles(strip) == 6)
    }

    @Test("Test Two Stacks Never Sit Side By Side")
    func testNoNeighbors() {
        let strip = TodayStrip([
            weighIn, meal(7), TodayMoment(id: "rest", kind: .rest, isDone: true), meal(9), meal(10), trained, meal(13), next(.dinner), steps
        ])
        #expect(stacks(strip) == [["weighIn", "meal7", "rest", "meal9", "meal10"]])
        #expect(circles(strip) == 5)
    }

    @Test("Test Nothing To Do, Nor Steps, Is Ever Stacked")
    func testToDoIsNeverStacked() {
        let toDo = [TodayMoment(id: "setUp", kind: .setUp), TodayMoment(id: "checkIn", kind: .checkIn), TodayMoment(id: "weighIn", kind: .weighIn), workout]
        let strip = TodayStrip([meal(7)] + toDo + [next(.dinner), steps])
        #expect(strip.stacks.isEmpty)
        #expect(strip.moments.map(\.id) == ["meal7", "setUp", "checkIn", "weighIn", "workout", "dinner", "steps"])
    }

    @Test("Test Later Meals Wait Behind The Next One, Unless One Is Shown")
    func testLaterMealsWait() {
        let morning = [TodayMoment(id: "checkIn", kind: .checkIn), TodayMoment(id: "weighIn", kind: .weighIn), next(.breakfast), workout, next(.lunch), next(.dinner), steps]
        #expect(TodayStrip(morning).moments.map(\.id) == ["checkIn", "weighIn", "breakfast", "workout", "lunch", "steps"])
        #expect(TodayStrip(morning, shownId: "dinner").moments.map(\.id) == ["checkIn", "weighIn", "breakfast", "workout", "dinner", "steps"])
    }

    @Test("Test A Stack Is Spoken With What Is In It")
    func testSpoken() {
        let meals = TodayStrip.Stack(moments: [meal(9, 36), meal(13, 52)])
        #expect(meals.spoken.hasPrefix("2 meals, 9"))
        #expect(meals.ribbonStack.stopIds == ["meal9", "meal13"])
        #expect(meals.ribbonStack.symbol == Symbol.meal)
        let mixed = TodayStrip.Stack(moments: [weighIn, meal(8)])
        #expect(mixed.spoken == "2 done, Weigh-in and Breakfast")
        #expect(mixed.ribbonStack.symbol == Symbol.selected)
    }
}
