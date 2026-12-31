//
//  DietPlanHistoryTests.swift
//  CompoundUnitTests
//

import Testing
import Foundation
@testable import Compound

/// A new target begins on a day, and the days before it keep the one they had.
struct DietPlanHistoryTests {

    private func plan(_ kcal: Double, startsOn: String? = nil, earlier: [DietPlan.EarlierTarget]? = nil) -> DietPlan {
        var plan = DietPlan(
            planId: "plan-\(Int(kcal))", userId: "user-1", createdAt: Date(timeIntervalSince1970: 1_790_000_000), tdeeEstimate: 2_600,
            preferredDiet: "balanced", calorieFloor: "standard", trainingType: "moderate", calorieDistribution: "even", proteinIntake: "moderate",
            days: (0..<7).map { DailyMacroTarget(calories: kcal + Double($0), proteinGrams: 160, carbGrams: 220, fatGrams: 70) }
        )
        plan.startsOn = startsOn
        plan.earlier = earlier
        return plan
    }

    @Test("Test The First Plan Has Nothing Before It")
    func testFirstPlan() {
        let first = plan(2_000).replacing(nil, from: "2026-10-14")
        #expect(first.startsOn == "2026-10-14")
        #expect(first.earlier == nil)
        // Days before the first plan are still read against it, as they always were.
        #expect(first.days(on: "2026-10-01") == first.days)
    }

    @Test("Test Each Day Has The Target In Force On It")
    func testThreePlans() {
        let first = plan(2_000)
        let second = plan(2_100).replacing(first, from: "2026-10-05")
        let third = plan(2_200).replacing(second, from: "2026-10-12")
        #expect(third.days(on: "2026-09-01").first?.calories == 2_000)
        #expect(third.days(on: "2026-10-04").first?.calories == 2_000)
        #expect(third.days(on: "2026-10-05").first?.calories == 2_100)
        #expect(third.days(on: "2026-10-11").first?.calories == 2_100)
        #expect(third.days(on: "2026-10-12").first?.calories == 2_200)
        #expect(third.days(on: "2027-01-01").first?.calories == 2_200)
    }

    /// Saved for tomorrow, then changed again today: no day ever had the one in between.
    @Test("Test A Target That Never Began Is Dropped")
    func testNeverBegan() {
        let second = plan(2_100).replacing(plan(2_000), from: "2026-10-15")
        let third = plan(2_200).replacing(second, from: "2026-10-15")
        #expect(third.earlier?.count == 1)
        #expect(third.days(on: "2026-10-14").first?.calories == 2_000)

        let today = plan(2_300).replacing(second, from: "2026-10-14")
        #expect(today.earlier?.count == 1)
        #expect(today.days(on: "2026-10-13").first?.calories == 2_000)
        #expect(today.days(on: "2026-10-14").first?.calories == 2_300)
    }

    @Test("Test The Same Targets Keep Their Beginning")
    func testSameTargets() {
        let old = plan(2_100).replacing(plan(2_000), from: "2026-10-05")
        let again = plan(2_100).replacing(old, from: "2026-10-12")
        #expect(again.startsOn == "2026-10-05")
        #expect(again.earlier == old.earlier)
    }

    @Test("Test The History Stops Growing")
    func testLongestHistory() {
        var current = plan(2_000)
        for week in 1...60 {
            let key = Date(timeIntervalSince1970: 1_790_000_000 + Double(week) * 7 * 86_400).dayKey
            current = plan(2_000 + Double(week) * 10).replacing(current, from: key)
        }
        #expect(current.earlier?.count == DietPlan.mostEarlier)
        #expect(current.earlier?.last?.days.first?.calories == 2_590)
    }

    /// The week begins on Sunday there, and the targets still come Monday first.
    @Test("Test A Week That Changed Halfway Has Both Targets", arguments: [1, 2])
    func testMixedWeek(firstWeekday: Int) throws {
        var calendar = Calendar.current
        calendar.firstWeekday = firstWeekday
        // Wednesday.
        let wednesday = try #require(calendar.date(from: DateComponents(year: 2026, month: 10, day: 14, hour: 12)))
        let changed = plan(3_000).replacing(plan(2_000), from: "2026-10-14")

        let week = changed.week(of: wednesday, calendar: calendar).map(\.calories)

        // Starting on Sunday, that Sunday is the 11th, before the change; starting on Monday it is the 18th.
        #expect(week == [2_000, 2_001, 3_002, 3_003, 3_004, 3_005, firstWeekday == 1 ? 2_006 : 3_006])
    }

    @Test("Test An Unfinished Week Of Targets Is None")
    func testShortPlan() {
        let short = DietPlan(
            planId: "plan-1", userId: "user-1", createdAt: Date(), tdeeEstimate: 2_600,
            preferredDiet: "balanced", calorieFloor: "standard", trainingType: "moderate", calorieDistribution: "even", proteinIntake: "moderate",
            days: [DailyMacroTarget(calories: 2_000, proteinGrams: 160, carbGrams: 220, fatGrams: 70)]
        )
        #expect(short.week(of: Date()).isEmpty)
    }

    /// Going back to the same every day takes the bigger days off the stored plan.
    @Test("Test Clearing The High Days Deletes Them")
    func testClearingHighDays() async throws {
        let write = try #require(try await FirestoreFieldWrite.replacing(plan(2_000)))
        #expect(Set(write.mergeFields).isSuperset(of: ["highDays", "startsOn", "earlier"]))
    }

    // MARK: - The picked days

    @Test("Test The Picked Days Get More And The Week Adds Up")
    func testPickedDays() {
        let week = NutritionTargets.dailyCalories(target: 2_400, floor: 1_200, distribution: .varied, trainingDaysPerWeek: 4, highDays: [5, 6])
        #expect(abs(week.reduce(0, +) - 7 * 2_400) < 0.01)
        #expect(week.indices.filter { week[$0] > 2_400 } == [5, 6])
        // Even stays even whatever was picked before.
        let even = NutritionTargets.dailyCalories(target: 2_400, floor: 1_200, distribution: .even, trainingDaysPerWeek: 4, highDays: [5, 6])
        #expect(Set(even) == [2_400])
    }

    /// Another target ends a break, and the days it already had stay as they were.
    @Test("Test A New Target Ends A Break And Keeps Its Days")
    func testNewTargetEndsABreak() throws {
        let start = try #require(Date(dayKey: "2026-10-05"))
        let first = plan(2_000)
        let spell = try #require(first.restSpell(burnKcal: 2_503, from: start, weeks: 2))
        let next = plan(2_100).replacing(first.adding(spell), from: "2026-10-12")
        #expect(next.days(on: "2026-10-11").first?.calories == 2_500)
        #expect(next.days(on: "2026-10-12").first?.calories == 2_100)
    }

    @Test("Test Nobody Is Taken Under The Floor For A Bigger Day")
    func testBiggerDayKeepsTheFloor() throws {
        let start = try #require(Date(dayKey: "2026-10-05"))
        #expect(plan(1_500).biggerDaySpell(on: start, kcal: 2_500, from: start, floorKcal: 1_500) == nil)
        let spell = try #require(plan(1_600).biggerDaySpell(on: start, kcal: 2_100, from: start, floorKcal: 1_500))
        #expect(spell.days.allSatisfy { $0.calories >= 1_499.9 })
    }
}
