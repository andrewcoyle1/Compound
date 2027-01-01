//
//  HabitsPresenterTests.swift
//  CompoundUnitTests
//
//  Created by Andrew Coyle on 20/09/2026.
//

import Testing
import Foundation
import SwiftUI
@testable import Compound

/// Weigh-ins, workouts and food, each week against the line at enough.
@MainActor
struct HabitsPresenterTests {

    private final class Interactor: SpyGlobalInteractor, HabitsInteractor {
        var trainingHabit: TrainingHabit?
        var userId: String? = "me"
        var workoutSessions: [WorkoutSessionModel] = []
        var bodyMeasurements: [BodyMeasurementEntry] = []
        var meals: [MealLogModel] = []
        var annotations: [NutritionDayAnnotation] = []
        var loggingBreak: LoggingBreak?
        var foodDays: FoodDays {
            FoodDays(meals: meals, annotations: annotations, loggingBreak: loggingBreak, calendar: HabitsPresenterTests.calendar) { _ in 2_400 }
        }
        var weeklyStreak: WeeklyStreak {
            WeeklyStreak.make(sessions: workoutSessions, userId: "me", goal: 3, now: HabitsPresenterTests.now, calendar: HabitsPresenterTests.calendar)
        }
        var isProvisional = false
        var currentExpenditure: ExpenditureEstimate {
            ExpenditureEstimate(
                day: HabitsPresenterTests.now, kcal: 2_400, source: .adaptive, isProvisional: isProvisional, trendWeightKg: 80,
                weeklyTrendChangeKg: 0, loggedDays: 26, weighInCount: 20, windowDays: 28, stepAdjustmentKcal: 0
            )
        }
        var weighInReminder = WeighInReminder()
        var foodDayOff: Int?
        var draftMeal: MealLogModel?
        var analyticsSettings = AnalyticsSettings(authorId: "me")
        var saveError: Error?
        func saveAnalyticsSettings(_ settings: AnalyticsSettings) async throws {
            if let saveError { throw saveError }
            analyticsSettings = settings
        }
        func saveNutritionDayAnnotations(_ new: [NutritionDayAnnotation]) async throws {
            if let saveError { throw saveError }
            annotations.append(contentsOf: new)
        }
    }

    private final class Router: HabitsRouter {
        func showHabitSetUpView(delegate: HabitSetUpDelegate) { shown.append("setUp") }
        let router: AnyRouter = TestRouting.anyRouter
        private(set) var shown: [String] = []
        private(set) var mealDays: [String] = []
        private(set) var alerts = 0

        func showLogWeightView() { shown.append("logWeight") }
        func showWorkoutsView(delegate: WorkoutsDelegate) { shown.append("workouts") }
        func showAddMealView(delegate: AddMealDelegate) { mealDays.append(delegate.mealLog.dayKey) }
        func showWeeklyGoalView() { shown.append("goal") }
        func showHabitHelpView(delegate: HabitHelpDelegate) { shown.append("help") }
        func showHabitDayView(presenter: HabitsPresenter) { shown.append("day") }
        func showHabitYearView(presenter: HabitsPresenter) { shown.append("year") }
        func showHabitLineView(presenter: HabitsPresenter) { shown.append("line") }
        func showAlert(error: Error) { alerts += 1 }
        func dismissLastScreen() { shown.append("dismiss") }
    }

    /// Weeks from Monday, in the zone the dates below are made in.
    private static let calendar: Calendar = {
        var calendar = Calendar(identifier: .gregorian)
        calendar.locale = Locale(identifier: "en_US")
        calendar.timeZone = .current
        calendar.firstWeekday = 2
        return calendar
    }()

    private static func date(_ day: Int, month: Int = 12, hour: Int = 12) -> Date {
        calendar.date(from: DateComponents(year: 2026, month: month, day: day, hour: hour)) ?? .distantPast
    }

    /// Wednesday, December 30, in the week that began on the 28th.
    private static let now = date(30, hour: 15)

    private let interactor = Interactor()
    private let router = Router()

    private func session(_ day: Int, month: Int = 12, isFinished: Bool = true, isDeleted: Bool = false, isRestDay: Bool = false) -> WorkoutSessionModel {
        let date = Self.date(day, month: month)
        var session = WorkoutSessionModel(
            id: UUID().uuidString, authorId: "me", name: "Push Day", dateCreated: date, endedAt: isFinished ? date : nil, exercises: []
        )
        session.deletedAt = isDeleted ? date : nil
        session.isRestDay = isRestDay
        return session
    }

    private func weighIn(_ day: Int, month: Int = 12, hour: Int = 8, weightKg: Double? = 72) -> BodyMeasurementEntry {
        BodyMeasurementEntry(id: UUID().uuidString, authorId: "me", weightKg: weightKg, date: Self.date(day, month: month, hour: hour))
    }

    private func meal(_ day: Int, _ kcal: Double) -> MealLogModel {
        let date = Self.date(day)
        let item = MealItemModel(
            itemId: UUID().uuidString, sourceType: .ingredient, sourceId: "food", displayName: "Food",
            amount: 1, unit: "serving", nutrients: [.calories: kcal]
        )
        return MealLogModel(mealId: UUID().uuidString, authorId: "me", dayKey: date.dayKey, date: date, items: [item])
    }

    private func makePresenter(_ habit: Habit = .weighedIn) -> HabitsPresenter {
        let presenter = HabitsPresenter(interactor: interactor, router: router, now: Self.now, calendar: Self.calendar)
        presenter.onHabitPicked(habit)
        return presenter
    }

    private func start(_ day: Int) -> Date { Self.calendar.startOfDay(for: Self.date(day)) }

    // MARK: - The line

    /// 14 weigh-ins in 21 days and 80% of days, for a week.
    @Test("Test The Line Follows What The Estimate Asks For")
    func testTheLine() {
        #expect(Habit.enoughWeighIns == 5)
        #expect(Habit.enoughFood == 6)
        #expect(makePresenter(.trained).week.enough == 3)
    }

    // MARK: - What counts

    @Test("Test Only Finished Workouts Count, And Two In A Day Are Two")
    func testTrained() {
        interactor.workoutSessions = [
            session(28), session(28), session(29, isFinished: false), session(29, isDeleted: true), session(29, isRestDay: true)
        ]
        let presenter = makePresenter(.trained)
        #expect(presenter.week.count == 2)
        #expect(presenter.week.isKept(start(28)))
        #expect(!presenter.week.isKept(start(29)))
    }

    @Test("Test Weighing In Twice Is One Day, And An Entry Without A Weight None")
    func testWeighedIn() {
        interactor.bodyMeasurements = [weighIn(28), weighIn(28, hour: 20), weighIn(29, weightKg: nil), weighIn(30)]
        #expect(makePresenter().week.count == 2)
    }

    @Test("Test One Coffee Is Not A Day Of Food, And A Fast Is")
    func testFood() {
        interactor.meals = [meal(28, 1_300), meal(28, 800), meal(29, 180)]
        #expect(makePresenter(.loggedFood).week.count == 1)
        interactor.annotations = [NutritionDayAnnotation(dayKey: Self.date(29).dayKey, authorId: "me", isFastingDay: true)]
        #expect(makePresenter(.loggedFood).week.count == 2)
        interactor.annotations = [NutritionDayAnnotation(dayKey: Self.date(28).dayKey, authorId: "me", isPartiallyLogged: true)]
        #expect(makePresenter(.loggedFood).week.count == 0)
    }

    // MARK: - How the week stands

    @Test("Test This Week Says What Is Left")
    func testStanding() {
        interactor.bodyMeasurements = [weighIn(20, month: 11), weighIn(28), weighIn(29)]
        // Today can still count, so five days are left.
        #expect(makePresenter().standing == "3 more is enough, with 5 days left")
        interactor.bodyMeasurements = [weighIn(20, month: 11)] + [21, 22, 23, 24, 25, 26].map { weighIn($0) }
        let presenter = makePresenter()
        #expect(presenter.standing == "5 more is enough, with 5 days left")
        presenter.onWeekPressed(presenter.weeks[6])
        #expect(presenter.standing == "Enough, and 1 over")
        presenter.onWeekPressed(presenter.weeks[5])
        #expect(presenter.standing == "Nothing this week")
        presenter.onThisWeekPressed()
        #expect(presenter.week.isNow)
    }

    @Test("Test The First Week Is No Failure")
    func testFirstWeek() {
        interactor.bodyMeasurements = [weighIn(29)]
        #expect(makePresenter().standing == "Next week is your first full one")
        #expect(!makePresenter().isNew)
        interactor.bodyMeasurements = []
        #expect(makePresenter().isNew)
    }

    @Test("Test Eight Weeks Up To Now, Or To The One Picked In The Year")
    func testWeeks() {
        interactor.bodyMeasurements = [weighIn(12, month: 1)]
        let presenter = makePresenter()
        #expect(presenter.weeks.count == 8)
        #expect(presenter.weeks.last?.isNow == true)
        #expect(presenter.label(presenter.weeks[7]) == "Now")
        presenter.onYearWeekPressed(presenter.yearWeeks[0])
        #expect(presenter.weeks.last?.id == Self.calendar.startOfDay(for: Self.date(12, month: 1)))
        #expect(presenter.week.count == 1)
    }

    @Test("Test A Year Runs From The First Week With Anything In It")
    func testYear() {
        interactor.bodyMeasurements = (14...18).map { weighIn($0) } + [weighIn(22)]
        let presenter = makePresenter()
        #expect(presenter.yearWeeks.count == 3)
        #expect(presenter.yearReached == 1)
        #expect(presenter.yearBefore == nil)
        #expect(!presenter.hasYearAfter)
    }

    // MARK: - What it means

    @Test("Test The Run Of Weeks Is Training's, And Passes Over An Empty One")
    func testRun() {
        interactor.workoutSessions = [7, 8, 9, 21, 22, 23].map { session($0) }
        #expect(makePresenter(.trained).note.title == "2 weeks to the line in a row")
        #expect(makePresenter().note.title == "Your trend can be trusted")
        interactor.isProvisional = true
        #expect(makePresenter().note.title == "A trend needs a few")
    }

    // MARK: - What to do

    @Test("Test The Button Starts What Is Picked, And A Weigh-In Done Today Is Done")
    func testAction() {
        interactor.bodyMeasurements = [weighIn(30)]
        let presenter = makePresenter()
        #expect(!presenter.hasAction)
        presenter.onHabitPicked(.trained)
        #expect(presenter.hasAction)
        presenter.onActionPressed()
        presenter.onHabitPicked(.loggedFood)
        presenter.onActionPressed()
        #expect(router.shown == ["workouts"])
        #expect(router.mealDays == [Self.now.dayKey])
    }

    // MARK: - A day of food

    @Test("Test Only A Day Gone By That Fell Short Can Be Asked About")
    func testAsking() {
        interactor.meals = [meal(28, 2_000), meal(29, 180), meal(30, 180)]
        let presenter = makePresenter(.loggedFood)
        #expect(!presenter.canAsk(about: start(28)))
        #expect(presenter.canAsk(about: start(29)))
        #expect(!presenter.canAsk(about: start(30)))
        presenter.onHabitPicked(.weighedIn)
        #expect(!presenter.canAsk(about: start(29)))
    }

    @Test("Test Saying It Was A Fast Counts The Day")
    func testFast() async {
        interactor.meals = [meal(28, 2_000), meal(29, 180)]
        let presenter = makePresenter(.loggedFood)
        presenter.onDayPressed(start(29))
        presenter.onAnswerPressed(.wasEverything)
        await presenter.onAnswerConfirmed()
        #expect(presenter.week.count == 2)
        #expect(router.shown == ["day", "dismiss"])
        // It opens on what was said the last time.
        presenter.onDayPressed(start(29))
        #expect(presenter.answer == .wasEverything)
    }

    @Test("Test The Rest Of The Day Is Added To That Day")
    func testAddingTheRest() async {
        interactor.meals = [meal(29, 180)]
        let presenter = makePresenter(.loggedFood)
        presenter.onDayPressed(start(29))
        await presenter.onAnswerConfirmed()
        #expect(router.mealDays == [start(29).dayKey])
        #expect(interactor.annotations.isEmpty)
    }

    @Test("Test An Answer That Isn't Saved Says So And Stays")
    func testFailedAnswer() async {
        interactor.meals = [meal(29, 180)]
        interactor.saveError = URLError(.cannotWriteToFile)
        let presenter = makePresenter(.loggedFood)
        presenter.onDayPressed(start(29))
        presenter.onAnswerPressed(.notInFull)
        await presenter.onAnswerConfirmed()
        #expect(router.alerts == 1)
        #expect(router.shown == ["day"])
    }

    // MARK: - What there is to do about it

    /// Every day but Saturday, for the eight full weeks before this one.
    private func weeksWithoutSaturdays() -> [MealLogModel] {
        (0..<56).compactMap { back -> MealLogModel? in
            guard let day = Self.calendar.date(byAdding: .day, value: -back, to: Self.date(27)),
                  Self.calendar.component(.weekday, from: day) != 7 else { return nil }
            let item = MealItemModel(
                itemId: UUID().uuidString, sourceType: .ingredient, sourceId: "food", displayName: "Food",
                amount: 1, unit: "serving", nutrients: [.calories: 2_200]
            )
            return MealLogModel(mealId: UUID().uuidString, authorId: "me", dayKey: day.dayKey, date: day, items: [item])
        }
    }

    @Test("Test The One Day That Gets Away Is Named, Until It Is Said To Be Off")
    func testLateDay() {
        interactor.meals = weeksWithoutSaturdays()
        let presenter = makePresenter(.loggedFood)
        presenter.reload()
        #expect(presenter.lateDay == HabitLog.LateDay(weekday: 7, kept: 0, weeks: 8))
        presenter.onLateDayPressed()
        #expect(router.shown == ["help"])

        interactor.foodDayOff = 7
        presenter.reload()
        #expect(presenter.lateDay == nil)
    }

    @Test("Test Nothing Is Named With Two Days Alike Or Too Few Weeks")
    func testNoLateDay() {
        let all = weeksWithoutSaturdays()
        interactor.meals = all.filter { Self.calendar.component(.weekday, from: $0.date) != 1 }
        let presenter = makePresenter(.loggedFood)
        presenter.reload()
        #expect(presenter.lateDay == nil)
        interactor.meals = Array(all.prefix(20))
        presenter.reload()
        #expect(presenter.lateDay == nil)
    }

    @Test("Test Only A Past Day Without A Weigh-In Can Be Put In")
    func testMissedWeighIn() {
        interactor.bodyMeasurements = [weighIn(28)]
        let presenter = makePresenter()
        #expect(!presenter.canOpen(start(28)))
        #expect(presenter.canOpen(start(29)))
        #expect(!presenter.canOpen(start(30)))
        presenter.onDayPressed(start(29))
        #expect(router.shown == ["help"])
    }

    // MARK: - Taking one off

    @Test("Test One Can Go And Come Back, And The Last Stays")
    func testHiding() async {
        let presenter = makePresenter()
        await presenter.onShownChanged(.weighedIn, isShown: false)
        #expect(presenter.habits == [.trained, .loggedFood])
        #expect(presenter.habit == .trained)
        await presenter.onShownChanged(.loggedFood, isShown: false)
        await presenter.onShownChanged(.trained, isShown: false)
        #expect(presenter.habits == [.trained])
        await presenter.onShownChanged(.weighedIn, isShown: true)
        #expect(presenter.habits == [.weighedIn, .trained])
        #expect(!interactor.analyticsSettings.isWeightHidden)
    }

    /// Ten minutes counts as one, and a week a spare filled says so.
    @Test("Test Short Workouts And Filled Weeks Show In The Weeks")
    func testShortWorkoutsAndFilledWeeks() throws {
        // Four weeks at 3, from November 23, then one workout in the week of December 21.
        var sessions = [(23, 11), (24, 11), (25, 11), (30, 11), (1, 12), (2, 12), (7, 12), (8, 12), (9, 12), (14, 12), (15, 12), (16, 12), (22, 12)]
            .map { session($0.0, month: $0.1) }
        sessions[12].isShort = true
        interactor.workoutSessions = sessions
        let presenter = HabitsPresenter(interactor: interactor, router: router, now: Self.now, calendar: Self.calendar)
        presenter.onHabitPicked(.trained)

        let filled = try #require(presenter.weeks.dropLast().last)
        #expect(filled.isFilled)
        #expect(filled.shorts == 1)
        #expect(filled.count == 1)
        presenter.onWeekPressed(filled)
        #expect(presenter.standing == "A spare week filled the gap")
        #expect(presenter.spares.title == "No spare week yet")
        #expect(presenter.spares.detail == "The next comes at 8 weeks.")
    }

    @Test("Test The Training Plan Is Offered Only After A Workout")
    func testTheTrainingPlan() {
        let presenter = HabitsPresenter(interactor: interactor, router: router, now: Self.now, calendar: Self.calendar)
        #expect(!presenter.offersTrainingPlan)
        interactor.workoutSessions = [session(29)]
        presenter.reload()
        #expect(presenter.offersTrainingPlan)

        interactor.trainingHabit = TrainingHabit(days: [1, 3], cue: "After work", minutes: 1_050, reminds: true)

        #expect(!presenter.offersTrainingPlan)
        #expect(presenter.trainingPlan?.title == "After work")
        #expect(presenter.trainingPlan?.detail == "Mon and Wed, reminder on")
        presenter.onTrainingPlanPressed(.when)
        #expect(router.shown == ["setUp"])
    }
}
