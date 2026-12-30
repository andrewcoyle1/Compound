//
//  HabitHelpTests.swift
//  CompoundUnitTests
//

import Foundation
import Testing
@testable import Compound

/// Being asked to weigh in, the day of food that gets away, and a weigh-in that wasn't written down.
@MainActor
struct HabitHelpTests {

    private final class Interactor: SpyGlobalInteractor, HabitHelpInteractor {
        var userId: String? = "me"
        var bodyMeasurements: [BodyMeasurementEntry] = []
        var userMeals: [MealLogModel] = []
        var weighInReminder = WeighInReminder()
        var isAllowed = true
        var saveError: Error?
        var healthSends: BodyMeasurementEntry?
        private(set) var askedAt: Date?
        private(set) var dayOff: Int?

        func allowsReminders() async -> Bool { isAllowed }
        func setWeighInReminder(_ reminder: WeighInReminder) async { weighInReminder = reminder }
        func remindOfFood(at date: Date) async { askedAt = date }
        func setFoodDayOff(_ weekday: Int?) { dayOff = weekday }
        func saveMeal(_ meal: MealLogModel) async throws {
            if let saveError { throw saveError }
            userMeals.append(meal)
        }
        func syncWeightFromHealthKit() async { if let healthSends { bodyMeasurements.append(healthSends) } }
    }

    private final class Router: HabitHelpRouter {
        let router: AnyRouter = TestRouting.anyRouter
        private(set) var shown: [String] = []
        private(set) var weighInDate: Date?
        func showLogWeightView(on date: Date) { weighInDate = date }
        func showSimpleAlert(title: String, subtitle: String?) { shown.append("alert") }
        func showAlert(title: String, error: Error) { shown.append("error") }
        func dismissScreen() { shown.append("dismiss") }
    }

    /// Weeks from Monday.
    private static let calendar: Calendar = {
        var calendar = Calendar(identifier: .gregorian)
        calendar.locale = Locale(identifier: "en_US")
        calendar.timeZone = .current
        calendar.firstWeekday = 2
        return calendar
    }()

    private static func date(_ day: Int, hour: Int = 12, minute: Int = 0) -> Date {
        calendar.date(from: DateComponents(year: 2026, month: 12, day: day, hour: hour, minute: minute)) ?? .distantPast
    }

    /// Wednesday, December 16.
    private static let now = date(16, hour: 6)

    private let interactor = Interactor()
    private let router = Router()

    private func presenter(_ page: HabitHelpDelegate.Page) -> HabitHelpPresenter {
        HabitHelpPresenter(
            interactor: interactor, router: router, delegate: HabitHelpDelegate(page: page), now: Self.now, calendar: Self.calendar
        )
    }

    private func weighIn(_ day: Int, hour: Int = 7, minute: Int = 0) -> BodyMeasurementEntry {
        BodyMeasurementEntry(id: "weigh-\(day)", authorId: "me", weightKg: 72, date: Self.date(day, hour: hour, minute: minute))
    }

    private func meal(_ day: Int) -> MealLogModel {
        let date = Self.date(day, hour: 13)
        let item = MealItemModel(
            itemId: "item", sourceType: .ingredient, sourceId: "food", displayName: "Food", amount: 1, unit: "serving", nutrients: [.calories: 700]
        )
        return MealLogModel(mealId: "meal-\(day)", authorId: "me", dayKey: date.dayKey, date: date, items: [item])
    }

    // MARK: - When it asks

    private func days(_ reminder: WeighInReminder, weighed: [Int]) -> [Int] {
        let days = Set(weighed.map { Self.calendar.startOfDay(for: Self.date($0)) })
        return reminder.dates(weighed: days, enough: 5, now: Self.now, calendar: Self.calendar).map { Self.calendar.component(.day, from: $0) }
    }

    @Test("Test It Asks Once A Day, And Not On One Already Weighed Or A Time Gone By")
    func testDates() {
        #expect(days(WeighInReminder(), weighed: []).isEmpty)
        #expect(days(WeighInReminder(isOn: true), weighed: []) == Array(16...29))
        #expect(days(WeighInReminder(isOn: true), weighed: [16]) == Array(17...29))
        #expect(days(WeighInReminder(isOn: true, minutes: 300), weighed: []) == Array(17...29))
    }

    @Test("Test It Stops At Enough For That Week Alone, And Leaves Weekends Out")
    func testStops() {
        #expect(days(WeighInReminder(isOn: true), weighed: [14, 15, 16, 17, 18]) == Array(21...29))
        #expect(days(WeighInReminder(isOn: true, stopsAtEnough: false), weighed: [14, 15, 16, 17, 18]) == Array(19...29))
        #expect(days(WeighInReminder(isOn: true, skipsWeekends: true), weighed: []) == [16, 17, 18, 21, 22, 23, 24, 25, 28, 29])
    }

    @Test("Test The Usual Time Is The Middle One, Once There Are Three")
    func testUsualTime() {
        let mornings = [weighIn(1, hour: 6, minute: 50), weighIn(2, hour: 7, minute: 18), weighIn(3, hour: 21)].map(\.date)
        #expect(WeighInReminder.usualMinutes(Array(mornings.prefix(2)), calendar: Self.calendar) == nil)
        #expect(WeighInReminder.usualMinutes(mornings, calendar: Self.calendar) == 7 * 60 + 15)
    }

    @Test("Test It Isn't On Until Notifications Are Allowed")
    func testNotAllowed() async {
        interactor.isAllowed = false
        let presenter = presenter(.reminder)
        await presenter.onRemindPressed()
        #expect(!interactor.weighInReminder.isOn)
        #expect(router.shown == ["alert"])
        interactor.isAllowed = true
        await presenter.onRemindPressed()
        #expect(interactor.weighInReminder.isOn)
        await presenter.onStopRemindingPressed()
        #expect(!interactor.weighInReminder.isOn)
    }

    // MARK: - The day that gets away

    private let saturday = HabitLog.LateDay(weekday: 7, kept: 2, weeks: 8)

    @Test("Test The Last Saturday With Food Goes Onto The One Without")
    func testCopying() async {
        interactor.userMeals = [meal(5)]
        let presenter = presenter(.lateDay(saturday))
        #expect(presenter.choice == .copy)
        await presenter.onLateActionPressed()
        #expect(interactor.userMeals.map(\.dayKey) == [Self.date(5).dayKey, Self.date(12).dayKey])
        #expect(interactor.userMeals.last?.mealId != "meal-5")
        #expect(router.shown == ["dismiss"])
    }

    @Test("Test There Is Nothing To Copy Onto A Saturday With Food")
    func testNothingToCopy() async {
        interactor.userMeals = [meal(5), meal(12)]
        let presenter = presenter(.lateDay(saturday))
        #expect(presenter.lateChoices == [.ask, .off])
        await presenter.onLateActionPressed()
        #expect(interactor.askedAt == Self.date(19, hour: 20))
        presenter.onLateChoicePressed(.off)
        await presenter.onLateActionPressed()
        #expect(interactor.dayOff == 7)
    }

    @Test("Test A Copy That Isn't Saved Says So")
    func testFailedCopy() async {
        interactor.userMeals = [meal(5)]
        interactor.saveError = URLError(.cannotWriteToFile)
        await presenter(.lateDay(saturday)).onLateActionPressed()
        #expect(router.shown == ["error"])
    }

    // MARK: - A missed weigh-in

    @Test("Test Health Can Have It, And Otherwise It Is Put In On That Day")
    func testMissedWeighIn() async throws {
        let presenter = presenter(.missedWeighIn(Self.calendar.startOfDay(for: Self.date(11))))
        await presenter.onHealthPressed()
        #expect(presenter.found == nil)
        presenter.onPutInPressed()
        #expect(Self.calendar.isDate(try #require(router.weighInDate), inSameDayAs: Self.date(11)))

        interactor.healthSends = weighIn(11)
        await presenter.onHealthPressed()
        #expect(presenter.found?.id == "weigh-11")
        presenter.onPutInPressed()
        #expect(router.shown == ["dismiss"])
    }
}
