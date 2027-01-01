//
//  TodayMomentsTests.swift
//  CompoundUnitTests
//

import Testing
import Foundation
@testable import Compound

/// The day as a row of moments: their order, what the screen opens on and what they are called.
/// The cases follow the React Native app's `moments.test.ts` and `momentText.test.ts`.
struct TodayMomentsTests {

    private let calendar = Calendar.current

    /// December 2026. The 26th is the day under test, and the 19th the same day a week before.
    private func at(_ day: Int, _ hour: Int, _ minute: Int = 0) -> Date {
        calendar.date(from: DateComponents(year: 2026, month: 12, day: day, hour: hour, minute: minute)) ?? .distantPast
    }

    private func meal(_ id: String, _ date: Date) -> MealLogModel {
        MealLogModel(mealId: id, authorId: "me", dayKey: date.dayKey, date: date, items: [.mock])
    }

    private var now: Date { at(26, 16, 30) }

    /// Weighed in and three meals eaten today; a workout, a lunch and a dinner on the same day last week.
    private func input(_ change: (inout TodayMoments.Input) -> Void = { _ in }) -> TodayMoments.Input {
        var input = TodayMoments.Input(
            workoutTimes: [at(19, 18, 5)],
            meals: [
                meal("last-lunch", at(19, 12, 40)), meal("last-dinner", at(19, 20)),
                meal("one", at(26, 7, 15)), meal("two", at(26, 12, 30)), meal("three", at(26, 16))
            ],
            weighInTimes: [at(19, 7), at(26, 7)],
            training: .planned(name: "Pull Day A"),
            steps: (isDone: true, fraction: 1)
        )
        change(&input)
        return input
    }

    private func ids(_ moments: TodayMoments) -> [String] {
        moments.all.map { $0.isDone ? "\($0.eventName) done" : $0.eventName }
    }

    // MARK: - Times

    @Test("Test A Meal Is Named By Its Hour")
    func testAMealIsNamedByItsHour() {
        let names = [3, 4, 10, 11, 15, 16, 17, 21, 22].map { MealName(at: at(26, $0)) }
        #expect(names == [.snack, .breakfast, .breakfast, .lunch, .lunch, .snack, .dinner, .dinner, .snack])
    }

    @Test("Test The Planned Time Is The First On The Same Day Last Week")
    func testPlannedTime() {
        #expect(TodayMoments.plannedTime([at(19, 19), at(19, 17, 34), at(18, 8), at(25, 8), at(26, 8)], now: now) == at(26, 17, 34))
        #expect(TodayMoments.plannedTime([at(12, 17), at(18, 17), at(20, 17), at(25, 17)], now: now) == nil)
    }

    @Test("Test Last Week's Meals Are Expected Until Two Hours Late")
    func testExpectedMeals() {
        let meals = [meal("1", at(19, 12, 40)), meal("2", at(19, 19)), meal("3", at(25, 8))]
        let named = { (time: Date, all: [MealLogModel]) in TodayMoments.expectedMeals(all, now: time).map(\.name) }
        #expect(named(at(26, 9), meals) == [.lunch, .dinner])
        #expect(named(at(26, 14, 40), meals) == [.lunch, .dinner])
        #expect(named(at(26, 14, 41), meals) == [.dinner])
        #expect(named(at(26, 13), meals + [meal("today", at(26, 12))]) == [.dinner])
    }

    // MARK: - The order

    @Test("Test What Was Done Comes First, Then What Is To Come, Then Steps")
    func testOrder() {
        let day = TodayMoments.build(input(), now: now)
        #expect(ids(day) == ["weigh_in done", "meals done", "meals done", "meals done", "workout", "next_meal", "steps done"])
        #expect(day.all[4].time == at(26, 18, 5))
        #expect(day.all[5].time == at(26, 20))
        #expect(day.behind == 4)
    }

    @Test("Test A Late Workout Keeps Its Place Without Its Time")
    func testALateWorkout() {
        let day = TodayMoments.build(input(), now: at(26, 19))
        #expect(ids(day).suffix(3) == ["workout", "next_meal", "steps done"])
        #expect(day.all[4].time == nil)
    }

    @Test("Test A Workout With No Time Goes After The Morning")
    func testAWorkoutWithNoTime() {
        let early = TodayMoments.build(input {
            $0.workoutTimes = []
            $0.meals = [meal("b", at(19, 8)), meal("l", at(19, 12, 40))]
        }, now: at(26, 6))
        let kinds = early.all.map(\.kind)
        let workout = kinds.firstIndex(of: .workout) ?? -1
        #expect((kinds.firstIndex(of: .nextMeal(.breakfast, isLast: false)) ?? .max) < workout)
        #expect(workout < (kinds.firstIndex(of: .nextMeal(.lunch, isLast: true)) ?? -1))
    }

    @Test("Test The First Meals Share A Circle When There Are Too Many")
    func testTooManyMeals() {
        let many = [8, 9, 10, 11, 12, 13].map { meal("\($0)", at(26, $0)) }
        let day = TodayMoments.build(input { $0.meals = [meal("d", at(19, 20))] + many }, now: now)
        #expect(day.all.count == TodayMoments.most)
        let counts = day.all.compactMap { moment -> Int? in
            guard case .meals(let meals) = moment.kind else { return nil }
            return meals.count
        }
        #expect(counts == [4, 1, 1])
    }

    @Test("Test A Break Asks For No Food")
    func testABreak() {
        let day = ids(TodayMoments.build(input { $0.isOnBreak = true }, now: now))
        #expect(day.contains("logging_break"))
        #expect(!day.contains("next_meal"))
    }

    @Test("Test A New Account Is Offered Its First Things")
    func testANewAccount() {
        #expect(ids(TodayMoments.build(TodayMoments.Input(offersHealth: true), now: now)) == ["program", "next_meal", "weigh_in", "health"])
        #expect(ids(TodayMoments.build(TodayMoments.Input(), now: now)) == ["program", "next_meal", "weigh_in"])
    }

    // MARK: - What it opens on

    private func opens(
        _ input: TodayMoments.Input,
        now: Date? = nil,
        isUnderWay: Bool = false,
        isComplete: Bool = false,
        isNew: Bool = false
    ) -> String? {
        let time = now ?? self.now
        return TodayMoments.build(input, now: time)
            .opening(isUnderWay: isUnderWay, isComplete: isComplete, isNew: isNew, now: time)?.eventName
    }

    @Test("Test The Day Opens On What Is Next")
    func testOpensOnWhatIsNext() {
        #expect(opens(input()) == "workout")
        #expect(opens(input { $0.training = .done(name: "Legs"); $0.trainedAt = at(26, 9) }) == "next_meal")
        #expect(opens(input { $0.training = .restDay }) == "next_meal")
    }

    @Test("Test A Waiting Check-In Comes First, But A Workout Under Way Before It")
    func testOpensOnACheckIn() {
        let week = input { $0.hasCheckIn = true }
        #expect(opens(week) == "check_in")
        #expect(opens(week, isUnderWay: true) == "workout")
    }

    @Test("Test A Finished Day Opens On Its Workout Or Rest")
    func testOpensOnAFinishedDay() {
        #expect(opens(input { $0.training = .done(name: "Legs") }, isComplete: true) == "workout")
        #expect(opens(input { $0.training = .restDay }, isComplete: true) == "rest")
    }

    @Test("Test A Missed Weigh-In Is Opened On Only Until Noon")
    func testOpensOnAWeighIn() {
        let missed = input { $0.weighInTimes = [at(19, 7)]; $0.meals = [] }
        #expect(opens(missed, now: at(26, 6)) == "weigh_in")
        #expect(opens(missed, now: at(26, 15)) == "workout")
    }

    @Test("Test Only A New Account Opens On Choosing A Program")
    func testOpensOnTheProgram() {
        #expect(opens(TodayMoments.Input(), isNew: true) == "program")
        #expect(opens(TodayMoments.Input()) == "next_meal")
        #expect(opens(input { $0.training = .nothingPlanned; $0.isOnBreak = true }) == "logging_break")
    }

    @Test("Test After A Long Gap The Workout Comes First")
    func testOpensOnAComeback() {
        let day = TodayMoments.build(input { $0.hasCheckIn = true }, now: at(26, 6))
        #expect(day.opening(isUnderWay: false, isComplete: false, isNew: false, isBack: true, now: at(26, 6))?.kind == .workout)
        let rest = TodayMoments.build(input { $0.hasCheckIn = true; $0.training = .restDay }, now: at(26, 6))
        #expect(rest.opening(isUnderWay: false, isComplete: false, isNew: false, isBack: true, now: at(26, 6))?.kind == .checkIn)
    }

    // MARK: - Names

    @Test("Test A Moment Is Captioned By Its Time, Else By Its Name")
    func testCaptions() {
        let american = Locale(identifier: "en_US")
        let workout = TodayMoment(id: "workout", kind: .workout, time: at(26, 17, 30))
        #expect(workout.caption(locale: american) == "~5:30")
        #expect(TodayMoment(id: "workout", kind: .workout, isDone: true, time: at(26, 17, 30)).caption(locale: american) == "5:30")
        #expect(TodayMoment(id: "workout", kind: .workout).caption(locale: american) == "Workout")
        let two = [meal("1", at(26, 8)), meal("2", at(26, 9))]
        #expect(TodayMoment(id: "1", kind: .meals(two), isDone: true, time: at(26, 8)).caption(locale: american) == "2 meals")
    }

    @Test("Test A Caption's Time Is Written As The Locale Writes It", arguments: [
        ("en_US", "5:30", "7:05"), ("en_GB", "17:30", "07:05"), ("es_ES", "17:30", "7:05"), ("es_US", "5:30", "7:05"), ("ko_KR", "5:30", "7:05")
    ])
    func testCaptionTimes(locale: String, evening: String, morning: String) {
        func caption(_ time: Date) -> String {
            TodayMoment(id: "workout", kind: .workout, isDone: true, time: time).caption(locale: Locale(identifier: locale))
        }
        #expect(caption(at(26, 17, 30)) == evening)
        #expect(caption(at(26, 7, 5)) == morning)
    }

    @Test("Test A Guess Is Spoken As One")
    func testSpoken() {
        #expect(TodayMoment(id: "workout", kind: .workout, time: at(26, 17, 30)).spoken.hasSuffix("as last week"))
        #expect(TodayMoment(id: "1", kind: .meals([meal("1", at(26, 7, 15))]), isDone: true, time: at(26, 7, 15)).spoken.hasPrefix("Breakfast, "))
    }

    @Test("Test A Title Is Sized By Its Longest Word")
    func testPosterSize() {
        #expect(StageMetrics.posterSize("Pull Day A", width: 190) == 60)
        #expect(StageMetrics.posterSize("Upper Hypertrophy", width: 190) == 28)
    }
}

/// What each moment puts on the stage, and what is remembered of a tap.
@MainActor
struct TodayStageTests {

    /// A Saturday afternoon, well away from midnight.
    private let now = Calendar.current.date(from: DateComponents(year: 2026, month: 12, day: 26, hour: 16, minute: 30)) ?? .distantPast

    private final class Clock {
        var time: Date
        init(_ time: Date) { self.time = time }
    }

    private struct Screen {
        let presenter: TodayPresenter
        let interactor: TodayPresenterTests.Interactor
        let router: TodayPresenterTests.Router
        let clock: Clock
    }

    private func makeScreen() -> Screen {
        let interactor = TodayPresenterTests.Interactor()
        let router = TodayPresenterTests.Router()
        let clock = Clock(now)
        let presenter = TodayPresenter(
            interactor: interactor,
            router: router,
            defaults: TestManagers.scratchDefaults("stage"),
            now: { clock.time }
        )
        return Screen(presenter: presenter, interactor: interactor, router: router, clock: clock)
    }

    private func macros(_ calories: Double, protein: Double = 100) -> DailyMacroTarget {
        DailyMacroTarget(calories: calories, proteinGrams: protein, carbGrams: 100, fatGrams: 50)
    }

    @Test("Test A Tapped Moment Stays Until The Day Turns")
    func testPicking() throws {
        let screen = makeScreen()
        let moments = screen.presenter.moments
        let first = try #require(screen.presenter.shownMoment(of: moments, delegate: TodayDelegate()))
        let other = try #require(moments.all.first { $0.id != first.id })

        screen.presenter.onMomentPicked(other.id, from: first, in: moments)
        #expect(screen.presenter.shownMoment(of: moments, delegate: TodayDelegate())?.id == other.id)
        #expect(screen.interactor.trackedEventNames.contains("TodayView_Moment_Press"))

        screen.clock.time = now.addingTimeInterval(24 * 3600)
        let tomorrow = screen.presenter.moments
        let opening = tomorrow.opening(isUnderWay: false, isComplete: false, isNew: true, now: screen.clock.time)
        #expect(screen.presenter.shownMoment(of: tomorrow, delegate: TodayDelegate())?.id == opening?.id)
    }

    @Test("Test What Is Left Is Counted, And Going Over Says So")
    func testFood() {
        let screen = makeScreen()
        screen.interactor.totals = macros(1_500, protein: 100)
        #expect(screen.presenter.foodStage(next: nil, isLast: true).label == "kcal logged today")
        #expect(screen.presenter.foodStage(next: nil, isLast: true).macros == nil)

        screen.interactor.target = macros(2_000, protein: 100)
        screen.presenter.onViewAppear(delegate: TodayDelegate())

        let dinner = screen.presenter.foodStage(next: .dinner, isLast: true)
        #expect(dinner.figure == "500")
        #expect(dinner.label == "kcal left for dinner")
        #expect(screen.presenter.foodStage(next: .lunch, isLast: false).label == "kcal left today")

        screen.interactor.totals = macros(2_100, protein: 100)
        let over = screen.presenter.foodStage(next: nil, isLast: true)
        #expect(over.figure == "100")
        #expect(over.label == "kcal over today's target")
    }

    @Test("Test A Meal Lists Its Foods, And A Long One Counts The Rest")
    func testMeals() {
        let screen = makeScreen()
        let item = MealItemModel.mock
        let short = MealLogModel(authorId: "me", dayKey: now.dayKey, date: now, items: [item, item])
        #expect(screen.presenter.mealsStage([short]).rows.map(\.name) == [item.displayName, item.displayName])
        #expect(screen.presenter.mealsStage([short]).meal == short)

        let long = MealLogModel(authorId: "me", dayKey: now.dayKey, date: now, items: Array(repeating: item, count: 6))
        let rows = screen.presenter.mealsStage([long]).rows
        #expect(rows.count == TodayPresenter.mealRowsShown)
        #expect(rows.last?.name == "+3")

        #expect(screen.presenter.mealsStage([short, long]).meal == nil)
        #expect(screen.presenter.mealsStage([short, long]).label == "kcal in 2 meals")
    }

    @Test("Test The Weigh-In Shows Thirty Days, And An Old One Says So")
    func testWeighIn() {
        let screen = makeScreen()
        #expect(screen.presenter.weighInStage.figure == nil)

        let day = { (offset: Int) in Calendar.current.date(byAdding: .day, value: -offset, to: now) ?? now }
        screen.interactor.bodyMeasurements = [
            BodyMeasurementEntry(authorId: "me", weightKg: 82, date: day(45)),
            BodyMeasurementEntry(authorId: "me", weightKg: 81, date: day(10)),
            BodyMeasurementEntry(authorId: "me", weightKg: 80.4, date: day(2))
        ]
        let old = screen.presenter.weighInStage
        #expect(!old.isToday)
        #expect(old.points.map(\.value) == [81, 80.4])
        #expect(old.label.hasSuffix("at your last weigh-in"))

        screen.interactor.bodyMeasurements.append(BodyMeasurementEntry(authorId: "me", weightKg: 80, date: now))
        #expect(screen.presenter.weighInStage.isToday)
        #expect(screen.presenter.weighInStage.label.hasSuffix("today"))
    }

    @Test("Test Ending A Break Ends It")
    func testEndingABreak() async {
        let screen = makeScreen()
        screen.interactor.openLoggingBreak = LoggingBreak(authorId: "me", startDate: now)
        #expect(screen.presenter.moments.all.contains { $0.kind == .loggingBreak })

        screen.presenter.onEndBreakPressed()

        #expect(await TestManagers.eventually { screen.interactor.endedBreakCount == 1 })
        #expect(!screen.presenter.moments.all.contains { $0.kind == .loggingBreak })
    }

    @Test("Test The First Day Has Its Own Title")
    func testTitle() {
        let screen = makeScreen()
        #expect(screen.presenter.title == "Your First Day")
        screen.interactor.workoutSessions = [DashboardFixture.session(id: "s", on: now.addingTimeInterval(-3 * 24 * 3600))]
        #expect(screen.presenter.title == "Saturday")
    }

    @Test("Test Only The Account's First Day Is Called That")
    func testAnOldAccountOnANewPhone() {
        let screen = makeScreen()
        screen.interactor.currentUser = UserModel(userId: "me", creationDate: now.addingTimeInterval(-90 * 24 * 3600))
        #expect(screen.presenter.title == "Saturday")
        screen.interactor.currentUser = UserModel(userId: "me", creationDate: now)
        #expect(screen.presenter.title == "Your First Day")
    }

    @Test("Test Not Today Ends The Hello Until Tomorrow")
    func testNotToday() {
        let screen = makeScreen()
        screen.interactor.workoutSessions = [DashboardFixture.session(id: "s", on: now.addingTimeInterval(-11 * 24 * 3600))]
        #expect(screen.presenter.comeback?.daysOff == 10)
        #expect(screen.presenter.greetsBack)

        screen.presenter.onNotTodayPressed()

        #expect(!screen.presenter.greetsBack)
        #expect(screen.presenter.picked != nil)
        #expect(screen.presenter.comeback != nil)
        screen.clock.time = now.addingTimeInterval(24 * 3600)
        #expect(screen.presenter.greetsBack)
    }

    @Test("Test The Fan Leaves Out What There Is Nothing To Show For")
    func testWeekFan() {
        let screen = makeScreen()
        screen.interactor.currentDietPlan = nil
        #expect(screen.presenter.weekFan.protein == nil)
        #expect(screen.presenter.weekFan.weight == nil)
        #expect(screen.presenter.weekFan.workouts.hasPrefix("0 of "))
    }

    /// Today is Saturday the 26th, and the check-in has waited since Monday the 21st.
    @Test("The fan shows the week a put-off check-in goes over")
    func putOffWeekFan() {
        let screen = makeScreen()
        screen.interactor.checkInState = .due(weekStart: Calendar.current.startOfDay(for: now.addingDays(-5)))
        screen.interactor.workoutSessions = [-12, -6, -5, -2].map { DashboardFixture.session(id: "\($0)", on: now.addingDays($0)) }
        #expect(screen.presenter.weekFan.workouts.hasPrefix("2 of "))
    }
}

/// How long a gap has to be, and the squares that show it.
struct TodayComebackTests {

    private let calendar = Calendar.current

    private func at(_ day: Int, _ hour: Int = 18) -> Date {
        calendar.date(from: DateComponents(year: 2026, month: 12, day: day, hour: hour)) ?? .distantPast
    }

    @Test("Test Ten Whole Days Off Count As A Gap")
    func testTheGap() {
        #expect(TodayComeback.make(workoutTimes: [at(15)], now: at(26, 7))?.daysOff == 10)
        #expect(TodayComeback.make(workoutTimes: [at(16)], now: at(26, 23)) == nil)
        #expect(TodayComeback.make(workoutTimes: [at(1), at(26, 6)], now: at(26, 7)) == nil)
        #expect(TodayComeback.make(workoutTimes: [], now: at(26)) == nil)
    }

    @Test("Test The Squares End Today")
    func testTheSquares() {
        let days = TodayComeback.make(workoutTimes: [at(13), at(15), at(15, 20)], now: at(26))?.days ?? []
        #expect(days.count == TodayComeback.daysShown)
        #expect(days.filter(\.hasTrained).map(\.id) == [0, 2])
    }
}
