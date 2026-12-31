//
//  CalendarPresenterTests.swift
//  CompoundUnitTests
//

import Testing
import Foundation
@testable import Compound

/// Nutrition's calendar: a month to a page, and what each month of food came to.
@MainActor
struct CalendarPresenterTests {

    private final class Interactor: CalendarInteractor {
        var meals: [MealLogModel] = []
        var annotations: [NutritionDayAnnotation] = []
        var foodDays: FoodDays { FoodDays(meals: meals, annotations: annotations) { _ in 2_400 } }

        func trackEvent(event: LoggableEvent) { }
        func trackScreenEvent(event: LoggableEvent) { }
    }

    private final class Router: CalendarRouter {
        let router: AnyRouter = TestRouting.anyRouter
        private(set) var dismissals = 0
        func dismissScreen() { dismissals += 1 }
    }

    private final class Host {
        var picked: [Date] = []
    }

    private let interactor = Interactor()
    private let router = Router()
    private let host = Host()

    /// Tuesday, December 22, in the afternoon.
    private static let now = date(22, hour: 15)

    private static func date(_ day: Int, month: Int = 12, year: Int = 2026, hour: Int = 0) -> Date {
        Calendar.current.date(from: DateComponents(year: year, month: month, day: day, hour: hour)) ?? .distantPast
    }

    private func meal(_ day: Int, month: Int = 12, kcal: Double) -> MealLogModel {
        let date = Self.date(day, month: month, hour: 12)
        let item = MealItemModel(
            itemId: UUID().uuidString, sourceType: .ingredient, sourceId: "food", displayName: "Food",
            amount: 1, unit: "serving", nutrients: [.calories: kcal]
        )
        return MealLogModel(mealId: UUID().uuidString, authorId: "me", dayKey: date.dayKey, date: date, items: [item])
    }

    private func presenter(on day: Date = now, markers: [Date: CalendarDayMarker] = [:]) -> CalendarPresenter {
        CalendarPresenter(
            interactor: interactor,
            router: router,
            delegate: CalendarDelegate(selectedDate: day, onDateSelected: { [host] in host.picked.append($0) }, markersByDay: { markers }),
            now: Self.now
        )
    }

    // MARK: - What a month came to

    @Test("Test The Average Is Taken Over The Full Days, And Today Isn't One Yet")
    func testTheAverageIsTakenOverTheFullDays() {
        // A coffee on the 3rd, and today's food so far.
        interactor.meals = [meal(1, kcal: 2_000), meal(2, kcal: 2_600), meal(3, kcal: 40), meal(22, kcal: 1_300)]

        let food = presenter().food

        #expect(food.averageKcal == 2_300)
        #expect(food.logged == 2)
        #expect(food.over == 21)
    }

    @Test("Test A Fast Counts And A Day Marked Incomplete Doesn't")
    func testAFastCountsAndAnIncompleteDayDoesNot() {
        interactor.meals = [meal(1, kcal: 2_400), meal(2, kcal: 2_000)]
        interactor.annotations = [
            NutritionDayAnnotation(dayKey: Self.date(2).dayKey, authorId: "me", isPartiallyLogged: true),
            NutritionDayAnnotation(dayKey: Self.date(3).dayKey, authorId: "me", isFastingDay: true)
        ]

        let food = presenter().food

        #expect(food.averageKcal == 1_200)
        #expect(food.logged == 2)
    }

    @Test("Test Turning The Page Averages The Month On It")
    func testTurningThePageAveragesTheMonthOnIt() throws {
        interactor.meals = [meal(1, kcal: 2_000), meal(10, month: 11, kcal: 2_500), meal(11, month: 11, kcal: 2_700)]
        let presenter = presenter()

        presenter.onMonthShown(try #require(presenter.month(by: -1)))

        #expect(presenter.shownMonth == Self.date(1, month: 11))
        #expect(presenter.food.averageKcal == 2_600)
        #expect(presenter.food.over == 30)
        #expect(!presenter.isThisMonth)
    }

    @Test("Test A Month To Come Has No Average And Counts No Days")
    func testAMonthToComeHasNoAverage() throws {
        let presenter = presenter()

        presenter.onMonthShown(try #require(presenter.month(by: 1)))

        #expect(presenter.averageText == Format.placeholder)
        #expect(presenter.loggedText == nil)
    }

    // MARK: - The pages

    @Test("Test It Opens On The Picked Day's Month")
    func testItOpensOnThePickedDaysMonth() {
        #expect(presenter(on: Self.date(18, month: 10, hour: 9)).shownMonth == Self.date(1, month: 10))
    }

    @Test("Test The Pages Reach The Oldest Day With Food, And Stop There")
    func testThePagesReachTheOldestDayWithFood() {
        let old = Self.date(9, month: 2, year: 2023)

        let presenter = presenter(markers: [old: .count(1)])

        #expect(presenter.months.first?.start == Self.date(1, month: 2, year: 2023))
        #expect(presenter.months.last?.start == Self.date(1, month: 6, year: 2027))
        presenter.onMonthShown(Self.date(1, month: 2, year: 2023))
        #expect(presenter.month(by: -1) == nil)
    }

    // MARK: - A day

    @Test("Test A Day To Come Has No Ring Until Something Is Planned On It")
    func testADayToComeHasNoRing() {
        let presenter = presenter(markers: [Self.date(24): .count(1)])

        #expect(presenter.hasRing(Self.date(3)))
        #expect(presenter.hasRing(Self.date(22)))
        #expect(!presenter.hasRing(Self.date(23)))
        #expect(presenter.hasRing(Self.date(24)))
    }

    @Test("Test A Day Says What It Holds, And Which Is Today")
    func testADaySaysWhatItHolds() {
        let presenter = presenter(markers: [Self.date(22): .goalProgress(value: 1_200, goal: 2_400, grace: 100)])

        #expect(presenter.ring(for: Self.date(22)).fraction == 0.5)
        #expect(presenter.ring(for: Self.date(22)).value.hasPrefix("Today, "))
        #expect(presenter.ring(for: Self.date(3)).value == "Nothing Logged")
        #expect(presenter.ring(for: Self.date(23)).value.isEmpty)
    }

    @Test("Test Pressing A Day Closes The Calendar And Tells The Host")
    func testPressingADayTellsTheHost() {
        presenter().onDatePressed(Self.date(4))

        #expect(router.dismissals == 1)
        #expect(host.picked == [Self.date(4)])
    }
}
