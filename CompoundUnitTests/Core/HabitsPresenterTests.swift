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

/// The Habits screen: how consistently the user trains, weighs in and logs food.
///
/// Consistency is a question of days, not counts: weighing in twice on Monday is one day of the
/// habit, not two.
@MainActor
struct HabitsPresenterTests {

    private final class Interactor: SpyGlobalInteractor, HabitsInteractor {
        var workoutSessions: [WorkoutSessionModel] = []
        var bodyMeasurements: [BodyMeasurementEntry] = []
        var userMeals: [MealLogModel] = []
        var weeklyStreak: WeeklyStreak {
            WeeklyStreak.make(sessions: workoutSessions, userId: "author-1", goal: 1, now: HabitsPresenterTests.now, calendar: HabitsPresenterTests.calendar)
        }
    }

    private final class Router: HabitsRouter {
        let router: AnyRouter = TestRouting.anyRouter
        private(set) var shown: [String] = []

        func showLogWeightView() { shown.append("logWeight") }
        func showNutritionView() { shown.append("nutrition") }
        func showWorkoutsView(delegate: WorkoutsDelegate) { shown.append("workouts") }
        func showWeighInConsistencyView(delegate: WeighInConsistencyDelegate, themeColor: Color?) { shown.append("weighIns") }
        func showWorkoutConsistencyView(delegate: WorkoutConsistencyDelegate, themeColor: Color?) { shown.append("workoutDays") }
        func showFoodLoggingConsistencyView(delegate: FoodLoggingConsistencyDelegate, themeColor: Color?) { shown.append("foodDays") }
        func showDevSettingsView() { }
    }

    /// Weeks from Sunday, in the zone the dates below are made in.
    private static let calendar: Calendar = {
        var calendar = Calendar(identifier: .gregorian)
        calendar.locale = Locale(identifier: "en_US")
        calendar.timeZone = .current
        calendar.firstWeekday = 1
        return calendar
    }()

    private static func date(_ day: Int, month: Int = 12, hour: Int = 12) -> Date {
        calendar.date(from: DateComponents(year: 2026, month: month, day: day, hour: hour)) ?? .distantPast
    }

    /// Wednesday, December 30.
    private static let now = date(30, hour: 15)

    private let interactor = Interactor()
    private let router = Router()

    private func session(_ day: Int, month: Int = 12, isFinished: Bool = true, isDeleted: Bool = false, isRestDay: Bool = false) -> WorkoutSessionModel {
        let date = Self.date(day, month: month)
        var session = WorkoutSessionModel(
            id: UUID().uuidString,
            authorId: "author-1",
            name: "Push Day",
            dateCreated: date,
            endedAt: isFinished ? date : nil,
            exercises: []
        )
        session.deletedAt = isDeleted ? date : nil
        session.isRestDay = isRestDay
        return session
    }

    private func weighIn(_ day: Int, hour: Int = 8, weightKg: Double? = 72) -> BodyMeasurementEntry {
        BodyMeasurementEntry(id: UUID().uuidString, authorId: "author-1", weightKg: weightKg, date: Self.date(day, hour: hour))
    }

    private func makePresenter() -> HabitsPresenter {
        let presenter = HabitsPresenter(interactor: interactor, router: router, now: Self.now, calendar: Self.calendar)
        presenter.onViewAppear()
        return presenter
    }

    // MARK: - The month

    @Test("Test December 2026 Starts On A Tuesday")
    func testMonth() {
        let month = HabitMonth(containing: Self.now, now: Self.now, calendar: Self.calendar)
        #expect(month.leading == 2)
        #expect(month.days.count == 31)
        #expect(month.elapsed == 30)
        var fromMonday = Self.calendar
        fromMonday.firstWeekday = 2
        #expect(HabitMonth(containing: Self.now, now: Self.now, calendar: fromMonday).leading == 1)
    }

    @Test("Test Months Go Back, And Never Past This One")
    func testMonths() {
        interactor.workoutSessions = [session(3), session(29, month: 11)]
        let presenter = makePresenter()
        presenter.onMonthPressed(by: 1)
        #expect(presenter.isThisMonth)
        #expect(presenter.keptCount == 1)
        presenter.onMonthPressed(by: -1)
        #expect(!presenter.isThisMonth)
        #expect(presenter.month.elapsed == 30)
        #expect(presenter.isKept(Self.calendar.startOfDay(for: Self.date(29, month: 11))))
        #expect(presenter.actionTitle == nil)
        #expect(presenter.streakText == nil)
    }

    @Test("Test The Week Starts Where This Person's Does")
    func testWeekdays() {
        #expect(makePresenter().weekdays == ["S", "M", "T", "W", "T", "F", "S"])
    }

    // MARK: - What counts

    @Test("Test Only Finished Workouts Count, And Two In A Day Once")
    func testTrained() {
        interactor.workoutSessions = [
            session(1), session(1), session(8),
            session(9, isFinished: false), session(10, isDeleted: true), session(11, isRestDay: true)
        ]
        #expect(makePresenter().count(of: .trained) == 2)
    }

    @Test("Test An Entry Without A Weight Is No Weigh-In")
    func testWeighedIn() {
        interactor.bodyMeasurements = [weighIn(2), weighIn(2, hour: 20), weighIn(3, weightKg: nil), weighIn(4)]
        #expect(makePresenter().count(of: .weighedIn) == 2)
    }

    @Test("Test A Day With No Calories Logged Doesn't Count")
    func testLoggedFood() {
        interactor.userMeals = [(5, 600.0), (5, 700), (6, 0)].enumerated().map { index, meal in
            let date = Self.date(meal.0)
            let item = MealItemModel(
                itemId: "item-\(index)", sourceType: .ingredient, sourceId: "food", displayName: "Food",
                amount: 1, unit: "serving", nutrients: [.calories: meal.1]
            )
            return MealLogModel(mealId: "meal-\(index)", authorId: "author-1", dayKey: date.dayKey, date: date, items: [item])
        }
        #expect(makePresenter().count(of: .loggedFood) == 1)
    }

    // MARK: - What to do

    @Test("Test The Button Goes Once It Is Done Today")
    func testAction() {
        interactor.bodyMeasurements = [weighIn(30)]
        let presenter = makePresenter()
        #expect(presenter.actionTitle == "Start Workout")
        presenter.onActionPressed()
        presenter.onHabitPicked(.weighedIn)
        #expect(presenter.actionTitle == nil)
        presenter.onHabitPicked(.loggedFood)
        #expect(presenter.actionTitle == "Log Meal")
        presenter.onActionPressed()
        #expect(router.shown == ["workouts", "nutrition"])
        #expect(interactor.trackedEventNames == ["HabitsView_Habit_Picked", "HabitsView_Habit_Picked"])
    }

    @Test("Test Each Habit Opens Its Own Days")
    func testEveryDay() {
        let presenter = makePresenter()
        for habit in Habit.allCases {
            presenter.onHabitPicked(habit)
            presenter.onEveryDayPressed()
        }
        #expect(router.shown == ["workoutDays", "weighIns", "foodDays"])
    }

    @Test("Test The Run Of Weeks Is Training's Alone")
    func testStreak() {
        interactor.workoutSessions = [session(15), session(22), session(29)]
        let presenter = makePresenter()
        #expect(presenter.streakText == "3 weeks in a row at your goal")
        presenter.onHabitPicked(.weighedIn)
        #expect(presenter.streakText == nil)
    }
}
