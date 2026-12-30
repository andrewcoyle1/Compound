//
//  MealChangesTests.swift
//  CompoundUnitTests
//

import Testing
import Foundation
@testable import Compound

struct MealChangesTests {

    private func item(_ id: String, amount: Double = 100) -> MealItemModel {
        MealItemModel(
            itemId: id, sourceType: .ingredient, sourceId: "food-\(id)", displayName: id, amount: amount, unit: "g",
            resolvedGrams: amount, nutrients: NutrientMap([.calories: amount * 2])
        )
    }

    private func meal(_ items: [MealItemModel], notes: String? = nil) -> MealLogModel {
        MealLogModel(mealId: "m", authorId: "me", dayKey: "2026-09-21", date: Date(timeIntervalSince1970: 1_000_000), items: items, notes: notes)
    }

    /// Another device's food stays when this one's changes are saved over it.
    @Test("Test They Are Made To The Meal As It Is Now")
    func testTheyAreMadeToTheMealAsItIsNow() {
        var changes = MealChanges()
        changes.change(item("rice", amount: 50))
        changes.takeOff("oil")

        let now = meal([item("rice"), item("oil"), item("egg")])

        #expect(changes.applied(to: now).items.map(\.itemId) == ["rice", "egg"])
        #expect(changes.applied(to: now).items.first?.amount == 50)
        #expect(changes.count(in: now) == 2)
    }

    @Test("Test A Change To A Food That Is Gone Is None")
    func testAChangeToAFoodThatIsGone() {
        var changes = MealChanges()
        changes.change(item("rice", amount: 50))
        #expect(changes.count(in: meal([item("egg")])) == 0)
    }

    @Test("Test A Swapped Food Can Be Put Back")
    func testASwappedFood() {
        var changes = MealChanges()
        let logged = meal([item("rice")])
        changes.swap("rice", for: item("pasta"))
        #expect(changes.applied(to: logged).items.map(\.displayName) == ["pasta"])

        changes.putBack("rice")
        #expect(changes.applied(to: logged).items.map(\.displayName) == ["rice", "pasta"])
    }

    @Test("Test Another Day Moves The Meal There")
    func testAnotherDay() {
        var changes = MealChanges()
        let logged = meal([item("rice")])
        #expect(changes.applied(to: logged).dayKey == "2026-09-21")
        let date = Date(timeIntervalSince1970: 2_000_000)
        changes.date = date

        #expect(changes.applied(to: logged).dayKey == date.dayKey)
        #expect(changes.applied(to: logged).mealId == "m")
        #expect(changes.count(in: logged) == 1)
    }

    /// A save leaves out a field with nothing in it, so a cleared note has to be saved as an empty one.
    @Test("Test A Cleared Note Is An Empty One")
    func testAClearedNote() {
        var changes = MealChanges()
        changes.notes = ""
        #expect(changes.applied(to: meal([], notes: "At work")).notes?.isEmpty == true)
        #expect(changes.count(in: meal([], notes: "At work")) == 1)
        #expect(changes.count(in: meal([])) == 0)
    }
}

struct LogAgainTests {
    private var calendar: Calendar {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = .gmt
        return calendar
    }

    @Test("Test This Evening Is Offered While It Is To Come")
    func testThisEvening() {
        let morning = Date(timeIntervalSince1970: 9 * 3_600)
        let night = Date(timeIntervalSince1970: 21 * 3_600)
        #expect(LogAgain.times(now: morning, calendar: calendar) == [.now, .evening, .tomorrow])
        #expect(LogAgain.times(now: night, calendar: calendar) == [.now, .tomorrow])
    }

    @Test("Test Tomorrow Is At The Time It Was Eaten")
    func testTomorrow() {
        let meal = MealLogModel(authorId: "me", dayKey: "1970-01-01", date: Date(timeIntervalSince1970: 12.5 * 3_600), items: [])
        let now = Date(timeIntervalSince1970: 86_400 + 20 * 3_600)
        let date = LogAgain(time: .tomorrow).date(of: meal, now: now, calendar: calendar)
        #expect(date.timeIntervalSince1970 == 2 * 86_400 + 12.5 * 3_600)
    }
}
