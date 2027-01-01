//
//  TodayShortDayTests.swift
//  CompoundUnitTests
//

import Testing
import Foundation
@testable import Compound

/// "Was that everything?" on Today: when it comes, and what each answer saves.
@MainActor
struct TodayShortDayTests {

    private typealias Interactor = TodayPresenterTests.Interactor
    private typealias Router = TodayPresenterTests.Router

    private final class Clock {
        var now: Date
        init(_ now: Date) { self.now = now }
    }

    private struct Screen {
        let presenter: TodayPresenter
        let interactor: Interactor
        let router: Router
        let clock: Clock
    }

    private let calendar = Calendar.current

    private func date(_ day: Int, _ hour: Int, _ minute: Int = 0) -> Date {
        calendar.date(from: DateComponents(year: 2026, month: 12, day: day, hour: hour, minute: minute)) ?? .distantPast
    }

    private func meal(_ day: Int, _ hour: Int, _ kcal: Double, minute: Int = 0, food: String = "Food") -> MealLogModel {
        let item = MealItemModel(
            itemId: UUID().uuidString, sourceType: .ingredient, sourceId: food, displayName: food, amount: 1, unit: "serving",
            nutrients: [.calories: kcal, .protein: kcal / 20]
        )
        return MealLogModel(authorId: "me", dayKey: date(day, hour).dayKey, date: date(day, hour, minute), items: [item])
    }

    private func wholeDay(_ day: Int) -> [MealLogModel] {
        [meal(day, 8, 500), meal(day, 13, 1_020), meal(day, 19, 780, minute: 30, food: "Chicken Breast")]
    }

    /// The morning of the 30th. The 10th to the 28th are whole, and `yesterday` is the 29th.
    private func makeScreen(yesterday: [(hour: Int, kcal: Double)] = [(8, 600), (13, 1_100)], days: ClosedRange<Int> = 10...28) -> Screen {
        let interactor = Interactor()
        interactor.currentDietPlan = nil
        interactor.userMeals = days.flatMap(wholeDay) + yesterday.map { meal(29, $0.hour, $0.kcal) }
        interactor.totals = DailyMacroTarget(calories: 2_250, proteinGrams: 0, carbGrams: 0, fatGrams: 0)
        let router = Router()
        let clock = Clock(date(30, 8))
        let defaults = UserDefaults(suiteName: "short-day-\(UUID().uuidString)") ?? .standard
        return Screen(
            presenter: TodayPresenter(interactor: interactor, router: router, defaults: defaults, now: { clock.now }),
            interactor: interactor, router: router, clock: clock
        )
    }

    private var yesterdayKey: String { date(29, 12).dayKey }

    // MARK: - When it asks

    @Test("Test A Forgotten Dinner Is Asked About With The Usual One")
    func testForgottenDinner() throws {
        let reading = try #require(makeScreen().presenter.shortDay)
        #expect(reading.dayKey == yesterdayKey)
        #expect(reading.detail == "Yesterday: 1,700 kcal, no dinner")
        let usual = try #require(reading.usualMeal)
        #expect(usual.figures.calories == 780)
        #expect(usual.figures.proteinGrams == 39)
        #expect(usual.count == 14)
        #expect(usual.date == date(29, 19, 30))
        #expect(reading.picture == .plate([.chickenBreast]))
    }

    @Test("Test With Two Meals Gone There Is No Guess At One")
    func testTwoMissing() throws {
        let reading = try #require(makeScreen(yesterday: [(8, 500)]).presenter.shortDay)
        #expect(reading.detail == "Yesterday: 500 kcal, no lunch or dinner")
        #expect(reading.usualMeal == nil)
    }

    @Test("Test A Day That Looks Whole Or Has Nothing In It Is Left Alone")
    func testQuietDays() {
        #expect(makeScreen(yesterday: [(8, 500), (13, 600), (19, 650)]).presenter.shortDay == nil)
        #expect(makeScreen(yesterday: [(13, 2_050)]).presenter.shortDay == nil)
        #expect(makeScreen(yesterday: []).presenter.shortDay == nil)
        #expect(makeScreen(days: 24...28).presenter.shortDay == nil)
    }

    @Test("Test A Low Day That Was Planned Is Left Alone")
    func testPlannedLowDay() {
        let screen = makeScreen(yesterday: [(8, 450), (13, 1_000)])
        #expect(screen.presenter.shortDay != nil)
        screen.interactor.currentDietPlan = DietPlan(
            planId: "me", userId: "me", createdAt: .distantPast, tdeeEstimate: 2_600, preferredDiet: "balanced", calorieFloor: "standard",
            trainingType: "moderate", calorieDistribution: "even", proteinIntake: "moderate",
            days: Array(repeating: DailyMacroTarget(calories: 1_500, proteinGrams: 150, carbGrams: 100, fatGrams: 50), count: 7)
        )
        #expect(screen.presenter.shortDay == nil)
    }

    @Test("Test A Day From Apple Health Has No Meals To Miss")
    func testAppleHealth() {
        let screen = makeScreen(yesterday: [])
        let item = MealItemModel(
            itemId: "h", sourceType: .quickAdd, sourceId: "h", displayName: "Apple Health", amount: 1, unit: "serving",
            nutrients: [.calories: 1_700]
        )
        screen.interactor.userMeals.append(MealLogModel(
            mealId: MealLogModel.healthKitMealId(dayKey: yesterdayKey), authorId: "me", dayKey: yesterdayKey, date: date(29, 0), items: [item]
        ))
        #expect(screen.presenter.shortDay == nil)
    }

    @Test("Test It Waits For Four In The Morning")
    func testBeforeFour() {
        let screen = makeScreen()
        screen.clock.now = date(30, 3, 59)
        #expect(screen.presenter.shortDay == nil)
        screen.clock.now = date(30, 4)
        #expect(screen.presenter.shortDay != nil)
    }

    @Test("Test It Keeps Quiet When Food Or The Question Is Off, And In A Break")
    func testSwitchedOff() {
        let noFood = makeScreen()
        noFood.presenter.isTrainingOnly = true
        #expect(noFood.presenter.shortDay == nil)

        let off = makeScreen()
        off.interactor.nutritionStrategySettings.partialLoggingEnabled = false
        #expect(off.presenter.shortDay == nil)

        let paused = makeScreen()
        paused.interactor.openLoggingBreak = LoggingBreak(authorId: "me", startDate: date(30, 0))
        #expect(paused.presenter.shortDay == nil)
    }

    @Test("Test The Week's Story Asks Instead On The Day It Comes Due, And Only Then")
    func testCheckInMorning() {
        let screen = makeScreen()
        // The plan has to have run for part of an earlier week, and its day's target is above what they usually log.
        screen.interactor.currentDietPlan = DietPlan(
            planId: "me", userId: "me", createdAt: .distantPast, tdeeEstimate: 2_600, preferredDiet: "balanced", calorieFloor: "standard",
            trainingType: "moderate", calorieDistribution: "even", proteinIntake: "moderate",
            days: Array(repeating: DailyMacroTarget(calories: 2_600, proteinGrams: 150, carbGrams: 250, fatGrams: 80), count: 7)
        )
        screen.interactor.checkInState = .due(weekStart: date(28, 0))
        let weekday = calendar.component(.weekday, from: date(30, 8))
        screen.interactor.nutritionStrategySettings.checkInWeekday = weekday
        #expect(screen.presenter.shortDay == nil)
        screen.interactor.nutritionStrategySettings.checkInWeekday = weekday - 1
        #expect(screen.presenter.shortDay != nil)
    }

    // MARK: - Answers

    @Test("Test A Yes To A Day That Counts Anyway Saves Nothing And Isn't Asked Again")
    func testYes() async throws {
        let screen = makeScreen()
        await screen.presenter.onShortDayEverythingPressed(try #require(screen.presenter.shortDay))
        #expect(screen.interactor.annotations.isEmpty)
        #expect(screen.presenter.shortDayDone?.title == "Yesterday counts")
        screen.presenter.onViewDisappear(delegate: TodayDelegate())
        #expect(screen.presenter.shortDayDone == nil)
        #expect(screen.presenter.shortDay == nil)
    }

    @Test("Test A Yes To A Day Under Half Marks It So That It Counts, And Undo Takes That Back")
    func testYesUnderHalf() async throws {
        let screen = makeScreen(yesterday: [(8, 500), (13, 600)])
        await screen.presenter.onShortDayEverythingPressed(try #require(screen.presenter.shortDay))
        #expect(screen.interactor.annotations[yesterdayKey]?.isFastingDay == true)
        #expect(screen.interactor.foodDays.day(date(29, 0)).counts)
        await screen.presenter.onShortDayUndoPressed(try #require(screen.presenter.shortDayDone))
        #expect(screen.interactor.annotations.isEmpty)
        #expect(screen.presenter.shortDay != nil)
    }

    @Test("Test The Usual Dinner Goes On Yesterday, And Undo Takes It Off")
    func testAddUsual() async throws {
        let screen = makeScreen()
        let count = screen.interactor.userMeals.count
        let reading = try #require(screen.presenter.shortDay)
        await screen.presenter.onAddUsualMealPressed(reading)
        let added = try #require(screen.interactor.userMeals.last)
        #expect(added.dayKey == yesterdayKey)
        #expect(added.totalCalories == 780)
        #expect(added.date == date(29, 19, 30))
        #expect(screen.presenter.shortDayDone?.detail == "2,480 kcal, and it counts")
        await screen.presenter.onShortDayUndoPressed(try #require(screen.presenter.shortDayDone))
        #expect(screen.interactor.userMeals.count == count)
        #expect(screen.presenter.shortDay == reading)
    }

    @Test("Test A Guess Isn't Counted Toward The Next One")
    func testGuessesAreLeftOut() async throws {
        let screen = makeScreen(days: 15...28)
        await screen.presenter.onAddUsualMealPressed(try #require(screen.presenter.shortDay))
        screen.interactor.userMeals += [meal(30, 8, 600), meal(30, 13, 1_100)]
        screen.presenter.onViewDisappear(delegate: TodayDelegate())
        screen.clock.now = date(31, 8)
        let usual = try #require(screen.presenter.shortDay?.usualMeal)
        #expect(usual.count == 14)
        #expect(!usual.foodNames.contains("Usual Dinner"))
    }

    @Test("Test Leaving It Out Marks The Day, And A Failed Save Keeps The Question")
    func testLeaveOut() async throws {
        let screen = makeScreen()
        let reading = try #require(screen.presenter.shortDay)
        screen.interactor.annotationError = DashboardTestError.failed
        await screen.presenter.onLeaveShortDayOutPressed(reading)
        #expect(screen.presenter.shortDayDone == nil)
        #expect(screen.presenter.shortDay == reading)
        #expect(screen.router.alertTitles.count == 1)
        screen.interactor.annotationError = nil
        await screen.presenter.onLeaveShortDayOutPressed(reading)
        #expect(screen.interactor.annotations[yesterdayKey]?.isPartiallyLogged == true)
        #expect(screen.presenter.shortDayDone?.title == "Yesterday is left out")
    }

    @Test("Test Logging What Was Eaten Opens Yesterday Once The Sheet Is Gone")
    func testLog() throws {
        let screen = makeScreen()
        screen.presenter.onShortDayMissedPressed(try #require(screen.presenter.shortDay))
        screen.presenter.onLogShortDayPressed()
        #expect(screen.router.addMealDelegates.isEmpty)
        screen.router.onShortDayGone?()
        let logger = try #require(screen.router.addMealDelegates.first)
        #expect(logger.mealLog.dayKey == yesterdayKey)
        #expect(logger.mealLog.date == date(29, 19, 30))
        #expect(screen.presenter.shortDayDone == nil)
        logger.onLogged?("new")
        #expect(screen.presenter.shortDayDone?.detail == "2,250 kcal, and it counts")
        #expect(screen.presenter.shortDayDone?.canUndo == false)
    }

    @Test("Test Closing The Sheet Answers Nothing")
    func testSheetClosed() throws {
        let screen = makeScreen()
        screen.presenter.onShortDayMissedPressed(try #require(screen.presenter.shortDay))
        screen.router.onShortDayGone?()
        #expect(screen.router.addMealDelegates.isEmpty)
        #expect(screen.presenter.shortDay != nil)
    }

    // MARK: - Asking less

    @Test("Test Two Questions Left Alone Rest It For Two Weeks")
    func testIgnored() {
        let defaults = UserDefaults(suiteName: "short-day-\(UUID().uuidString)") ?? .standard
        let answers = ShortDayAnswers(defaults: defaults, userId: "me")
        answers.markShown(date(10, 0).dayKey)
        #expect(!answers.restsQuestion(about: date(11, 0)))
        answers.markShown(date(11, 0).dayKey)
        // The one still up isn't ignored yet.
        #expect(!answers.restsQuestion(about: date(11, 0)))
        #expect(answers.restsQuestion(about: date(12, 0)))
        #expect(answers.restsQuestion(about: date(25, 0)))
        #expect(!answers.restsQuestion(about: date(26, 0)))
        #expect(!ShortDayAnswers(defaults: defaults, userId: "other").restsQuestion(about: date(12, 0)))
    }

    @Test("Test A Day Asked About In The Story Doesn't Count Toward Resting")
    func testStoryAnswers() {
        let defaults = UserDefaults(suiteName: "short-day-\(UUID().uuidString)") ?? .standard
        let answers = ShortDayAnswers(defaults: defaults, userId: "me")
        answers.save(.yes, for: date(10, 0).dayKey)
        answers.markAskedInStory(date(11, 0).dayKey)
        #expect(answers.isAnswered(date(11, 0).dayKey))
        #expect(!answers.restsQuestion(about: date(12, 0)))
    }
}
