//
//  NutritionPresenterTests.swift
//  CompoundUnitTests
//
//  Created by Andrew Coyle on 21/09/2026.
//

import Testing
import Foundation
import SwiftUI
@testable import Compound

/// The Nutrition tab: the day's meals as plates, the meals it offers to log again, what is left to eat and
/// the rings above it.
///
/// Almost everything on this screen is derived rather than stored, and each piece quietly returns
/// something empty when its input is missing, so the tests below pin what the screen shows when there is
/// nothing to show as closely as what it shows when there is.
@MainActor
struct NutritionPresenterTests {

    // MARK: - Doubles

    final class Interactor: SpyGlobalInteractor, NutritionInteractor {
        var currentUser: UserModel? = UserModel(userId: "user-1")
        var userMeals: [MealLogModel] = []
        var draftMeal: MealLogModel?
        var currentDietPlan: DietPlan?
        var userImageUrl: String?
        var foodLogSettings = FoodLogSettings(authorId: "user-1")

        func canRequestHealthDataAuthorisation() -> Bool { false }
        func requestHealthKitAuthorisation(for scope: HealthDataScope) async throws { }
        func syncNutritionFromHealthKit() async { }

        /// Keyed by day, the way `MealLogManager` serves the screen.
        var mealsByDayKey: [String: [MealLogModel]] = [:]
        var totalsByDayKey: [String: DailyMacroTarget] = [:]

        private(set) var addedMeals: [MealLogModel] = []
        private(set) var deletedMealIds: [String] = []
        var writeError: Error?

        // MARK: ReminderOfferInteractor — the meal-reminder offer on this screen's first appear.
        var privateUserSettings = PrivateUserSettings()
        var weeklyStreak = WeeklyStreak.fixture(weeks: 0)
        func canRequestNotificationAuthorisation() async -> Bool { false }
        func requestPushAuthorisation() async throws -> Bool { true }
        private(set) var mealReminderAnswers: [Bool] = []
        var reminderError: Error?
        func setMealReminders(isEnabled: Bool) async throws {
            if let reminderError { throw reminderError }
            mealReminderAnswers.append(isEnabled)
            privateUserSettings.pushMealReminders = isEnabled
        }
        func setStreakReminder(isEnabled: Bool) async throws { }

        func getMeals(for dayKey: String) throws -> [MealLogModel] {
            mealsByDayKey[dayKey] ?? []
        }

        func getDailyTotals(dayKey: String) throws -> DailyMacroTarget {
            guard let totals = totalsByDayKey[dayKey] else { throw URLError(.fileDoesNotExist) }
            return totals
        }

        func addMeal(_ meal: MealLogModel) async throws {
            if let writeError { throw writeError }
            addedMeals.append(meal)
            mealsByDayKey[meal.dayKey, default: []].append(meal)
            userMeals.append(meal)
        }

        func deleteDraftMeal() throws { }

        func deleteMealAndSync(id: String, dayKey: String, authorId: String) async throws {
            if let writeError { throw writeError }
            deletedMealIds.append(id)
            mealsByDayKey[dayKey]?.removeAll { $0.mealId == id }
        }
    }

    final class Router: NutritionRouter {
        func showCoach(context: CoachContext) { }
        let router: AnyRouter = TestRouting.anyRouter
        private(set) var shown: [String] = []

        // The test target builds without -DDEV, so this cannot be wrapped in the same `#if` the
        // protocol declares it under — the conformance would be missing a requirement the app
        // module compiled in.
        func showDevSettingsView() { shown.append("devSettings") }

        func showMealDetailView(delegate: MealDetailDelegate) { shown.append("mealDetail") }
        func showYourPlanView(delegate: YourPlanDelegate) { shown.append("yourPlan") }
        private(set) var calendarDelegate: CalendarDelegate?
        func showCalendarViewZoom(
            delegate: CalendarDelegate,
            onDismiss: (() -> Void)?,
            onDidDismiss: (() -> Void)?,
            transitionId: String?,
            namespace: Namespace.ID
        ) {
            shown.append("calendar")
            calendarDelegate = delegate
        }
        func showProfileViewZoom(transitionId: String?, namespace: Namespace.ID) { shown.append("profile") }
        func showTimelineActionsView(delegate: TimelineActionsDelegate) { shown.append("timelineActions") }
        func showNutritionOverviewView(delegate: NutritionOverviewDelegate) { shown.append("nutritionOverview") }
        func showFoodsView() { shown.append("foods") }
        func showRecipesView() { shown.append("recipes") }
        private(set) var addMealDelegates: [AddMealDelegate] = []
        func showAddMealView(delegate: AddMealDelegate) {
            shown.append("addMeal")
            addMealDelegates.append(delegate)
        }
    }

    struct Screen {
        let presenter: NutritionPresenter
        let interactor: Interactor
        let router: Router
    }

    // MARK: - Fixtures

    /// Monday 21 September 2026, 12:00 UTC. A fixed weekday matters: the plan is indexed by one.
    private var monday: Date {
        var components = DateComponents()
        components.year = 2026
        components.month = 9
        components.day = 21
        components.hour = 12
        return Calendar.current.date(from: components)!
    }

    private func item(id: String, calories: Double) -> MealItemModel {
        MealItemModel(
            itemId: id,
            sourceType: .ingredient,
            sourceId: "source-1",
            displayName: "Food \(id)",
            amount: 100,
            unit: "g",
            resolvedGrams: 100,
            nutrients: NutrientMap([.calories: calories])
        )
    }

    private func meal(id: String, at date: Date, items: [MealItemModel]) -> MealLogModel {
        MealLogModel(mealId: id, authorId: "author-1", dayKey: date.dayKey, date: date, items: items)
    }

    /// A meal on the selected day at a given hour, carrying one item.
    private func meal(id: String, hour: Int, calories: Double = 100) -> MealLogModel {
        let date = Calendar.current.date(bySettingHour: hour, minute: 30, second: 0, of: monday)!
        return meal(id: id, at: date, items: [item(id: "\(id)-item", calories: calories)])
    }

    private func plan(days: [DailyMacroTarget]) -> DietPlan {
        DietPlan(
            planId: "plan-1",
            userId: "user-1",
            createdAt: monday,
            tdeeEstimate: 2500,
            preferredDiet: "Balanced",
            calorieFloor: "1800",
            trainingType: "Strength",
            calorieDistribution: "40/30/30",
            proteinIntake: "High",
            days: days
        )
    }

    /// Seven distinguishable days, so an off-by-one in the weekday lookup names the wrong one.
    private var weekOfTargets: [DailyMacroTarget] {
        var targets: [DailyMacroTarget] = []
        for index in 0..<7 {
            let offset = Double(index)
            targets.append(
                DailyMacroTarget(
                    calories: 2000 + offset,
                    proteinGrams: 100 + offset,
                    carbGrams: 200 + offset,
                    fatGrams: 50 + offset
                )
            )
        }
        return targets
    }

    private func makeScreen(
        date: Date? = nil,
        meals: [MealLogModel] = [],
        totals: DailyMacroTarget? = nil,
        plan: DietPlan? = nil,
        settings: FoodLogSettings? = nil
    ) -> Screen {
        let interactor = Interactor()
        let day = date ?? monday
        interactor.mealsByDayKey[day.dayKey] = meals
        interactor.userMeals = meals
        if let totals { interactor.totalsByDayKey[day.dayKey] = totals }
        interactor.currentDietPlan = plan
        if let settings { interactor.foodLogSettings = settings }

        let router = Router()
        let presenter = NutritionPresenter(interactor: interactor, router: router, arrivalDelay: .milliseconds(20))
        presenter.selectedDate = day
        return Screen(presenter: presenter, interactor: interactor, router: router)
    }

    // MARK: - The meal reminders' card

    /// Today, with nothing of the card's kept from another test.
    private func makeReminderScreen() -> Screen {
        let interactor = Interactor()
        let router = Router()
        let defaults = UserDefaults(suiteName: "NutritionReminders-\(UUID().uuidString)") ?? .standard
        return Screen(
            presenter: NutritionPresenter(interactor: interactor, router: router, defaults: defaults),
            interactor: interactor,
            router: router
        )
    }

    @Test("Test The Reminders Card Goes Once Answered", arguments: [true, false])
    func testRemindersCardGoesOnceAnswered(accepted: Bool) async {
        let screen = makeReminderScreen()
        #expect(screen.presenter.offersMealReminders)

        await screen.presenter.onMealRemindersAnswered(accepted: accepted)

        #expect(screen.interactor.mealReminderAnswers == [accepted])
        #expect(!screen.presenter.offersMealReminders)
    }

    @Test("Test The Reminders Card Comes Back When Its Answer Is Not Saved")
    func testRemindersCardComesBackAfterAFailure() async {
        let screen = makeReminderScreen()
        screen.interactor.reminderError = URLError(.unknown)

        await screen.presenter.onMealRemindersAnswered(accepted: true)

        #expect(screen.presenter.offersMealReminders)
    }

    @Test("Test The Reminders Card Is On Today Only")
    func testRemindersCardIsOnTodayOnly() {
        let screen = makeReminderScreen()
        screen.presenter.selectedDate = monday
        #expect(!screen.presenter.offersMealReminders)
    }

    // MARK: - The plan's weekday lookup

    /// The plan holds seven days starting Monday, but `Calendar` numbers weekdays from Sunday.
    /// Every day has to land on its own target — an off-by-one here shows the user the wrong
    /// calorie goal all day and is invisible unless the targets differ.
    @Test("Test Each Weekday Reads Its Own Target")
    func testEachWeekdayReadsItsOwnTarget() {
        let targets = weekOfTargets
        let calendar = Calendar.current

        // Monday through Sunday, in plan order.
        for offset in 0..<7 {
            let day = calendar.date(byAdding: .day, value: offset, to: monday)!
            let screen = makeScreen(date: day, plan: plan(days: targets))

            #expect(
                screen.presenter.dailyTarget == targets[offset],
                "day \(offset) after Monday read target \(String(describing: screen.presenter.dailyTarget?.calories))"
            )
        }
    }

    /// Without a plan there is no target, so there is only what was eaten to show.
    @Test("Test No Plan Means No Target")
    func testNoPlanMeansNoTarget() {
        let screen = makeScreen(plan: nil)

        #expect(screen.presenter.dailyTarget == nil)
        #expect(screen.presenter.figure.kind == .eaten)
    }

    /// A plan short of seven days must not index past its own array.
    @Test("Test A Short Plan Does Not Overrun")
    func testAShortPlanDoesNotOverrun() {
        let calendar = Calendar.current
        // Sunday is index 6, the last slot — a two-day plan has nothing there.
        let sunday = calendar.date(byAdding: .day, value: 6, to: monday)!
        let screen = makeScreen(date: sunday, plan: plan(days: Array(weekOfTargets.prefix(2))))

        #expect(screen.presenter.dailyTarget == nil)
    }

    // MARK: - The day

    /// Only the selected day is shown; yesterday's meals belong to yesterday.
    @Test("Test Another Days Meals Are Not Shown")
    func testAnotherDaysMealsAreNotShown() {
        let yesterday = Calendar.current.date(byAdding: .day, value: -1, to: monday)!
        let screen = makeScreen(meals: [meal(id: "today", hour: 9)])
        screen.interactor.mealsByDayKey[yesterday.dayKey] = [meal(id: "yesterday", at: yesterday, items: [])]

        #expect(screen.presenter.mealsForSelectedDate.map(\.mealId) == ["today"])
    }

    // MARK: - Deleting

    /// Deleting a whole meal removes it outright.
    @Test("Test Deleting A Meal Removes It")
    func testDeletingAMealRemovesIt() async {
        let logged = meal(id: "m1", hour: 9)
        let screen = makeScreen(meals: [logged])

        screen.presenter.deleteMeal(logged)
        await TestManagers.eventually { !screen.interactor.deletedMealIds.isEmpty }

        #expect(screen.interactor.deletedMealIds == ["m1"])
    }

    /// Its space stays where it was, and gives the very meal back.
    @Test("Test A Deleted Meal Can Be Put Back")
    func testADeletedMealCanBePutBack() async throws {
        let first = meal(id: "m1", hour: 9)
        let screen = makeScreen(meals: [first, meal(id: "m2", hour: 13)])

        screen.presenter.onDeleteMealPressed(first)
        await TestManagers.eventually { !screen.presenter.deletedToday.isEmpty }

        let space = try #require(screen.presenter.plates.first)
        #expect(space.id == "m1")
        #expect(space.offer == .putBack(first))
        #expect(!space.isFilled)

        screen.presenter.onOfferPressed(.putBack(first))
        await TestManagers.eventually { !screen.interactor.addedMeals.isEmpty }

        #expect(screen.interactor.addedMeals == [first])
        #expect(screen.presenter.deletedToday.isEmpty)
        #expect(screen.presenter.plates.first?.isFilled == true)
    }

    @Test("Test Leaving Closes The Space")
    func testLeavingClosesTheSpace() async {
        let logged = meal(id: "m1", hour: 9)
        let screen = makeScreen(meals: [logged])
        screen.presenter.onDeleteMealPressed(logged)
        await TestManagers.eventually { !screen.presenter.deletedToday.isEmpty }

        screen.presenter.onViewDisappear(delegate: NutritionDelegate())

        #expect(screen.presenter.deletedToday.isEmpty)
    }

    /// A failed delete is reported rather than swallowed, and the meal stays put.
    ///
    /// The alert itself is not observable from here: `showAlert(error:)` is a `GlobalRouter`
    /// extension rather than a protocol requirement, so the presenter's call dispatches
    /// statically to the extension and never reaches a double that redeclares it. The severe
    /// event logged alongside it is the signal this pins.
    @Test("Test A Failed Delete Is Reported")
    func testAFailedDeleteIsReported() async {
        let logged = meal(id: "m1", hour: 9)
        let screen = makeScreen(meals: [logged])
        screen.interactor.writeError = URLError(.notConnectedToInternet)

        screen.presenter.deleteMeal(logged)
        await TestManagers.eventually { screen.interactor.trackedEventNames.contains("NutritionView_SaveMeal_Fail") }

        #expect(screen.interactor.trackedEventNames.contains("NutritionView_SaveMeal_Fail"))
        #expect(screen.interactor.trackedEventNames.contains("NutritionView_SaveMeal_Success") == false)
        #expect(screen.interactor.deletedMealIds.isEmpty)
    }

    // MARK: - Calendar markers

    /// A day with a goal is marked with progress toward it, so the calendar cell fills.
    @Test("Test A Day With A Goal Is Marked With Progress")
    func testADayWithAGoalIsMarkedWithProgress() {
        let target = DailyMacroTarget(calories: 2000, proteinGrams: 100, carbGrams: 200, fatGrams: 50)
        let screen = makeScreen(
            meals: [meal(id: "m1", hour: 9, calories: 500), meal(id: "m2", hour: 13, calories: 300)],
            plan: plan(days: Array(repeating: target, count: 7))
        )

        let markers = screen.presenter.calorieMarkersByDay()
        let day = Calendar.current.startOfDay(for: monday)

        #expect(markers[day] == .goalProgress(value: 800, goal: 2000, grace: NutritionPresenter.calorieGrace))
    }

    /// Without a goal for that day the cell falls back to "something was logged" — a ring with
    /// nothing to fill toward would read as 0% and look like a day the user missed.
    @Test("Test A Day Without A Goal Falls Back To A Count")
    func testADayWithoutAGoalFallsBackToACount() {
        let screen = makeScreen(meals: [meal(id: "m1", hour: 9, calories: 500)], plan: nil)

        let markers = screen.presenter.calorieMarkersByDay()
        let day = Calendar.current.startOfDay(for: monday)

        #expect(markers[day] == .count(1))
    }

    /// Days with nothing logged carry no marker at all.
    @Test("Test Unlogged Days Carry No Marker")
    func testUnloggedDaysCarryNoMarker() {
        let screen = makeScreen(meals: [meal(id: "m1", hour: 9, calories: 500)], plan: nil)

        let markers = screen.presenter.calorieMarkersByDay()

        #expect(markers.count == 1)
    }

    // MARK: - Navigation

    /// The overview and timeline actions are opened for the day being looked at, not today.
    @Test("Test Navigation Opens The Expected Screens")
    func testNavigationOpensTheExpectedScreens() {
        let screen = makeScreen()

        screen.presenter.onNutritionOverviewPressed()
        screen.presenter.onTimelineActionsPressed()
        screen.presenter.onViewMealPressed(meal(id: "m1", hour: 9))

        #expect(screen.router.shown == ["nutritionOverview", "timelineActions", "mealDetail"])
    }

    /// The bars open the day's figures, so without them the library has to.
    @Test("Test The Bars Show Only With Targets And One Macro On")
    func testTheBarsShowOnlyWithTargetsAndOneMacroOn() {
        #expect(!makeScreen(plan: nil).presenter.showsMacros)
        let screen = makeScreen(plan: plan(days: weekOfTargets))
        #expect(screen.presenter.showsMacros)
        screen.interactor.foodLogSettings.showProteinRing = false
        screen.interactor.foodLogSettings.showCarbsRing = false
        #expect(screen.presenter.showsMacros)
        screen.interactor.foodLogSettings.showFatRing = false
        #expect(!screen.presenter.showsMacros)
    }

    @Test("Test Only A Day With Meals Can Be Copied Or Cleared")
    func testOnlyADayWithMealsCanBeCopiedOrCleared() {
        let screen = makeScreen(meals: [meal(id: "m1", hour: 9)])
        #expect(screen.presenter.hasMeals)
        screen.presenter.selectedDate = monday.addingTimeInterval(-7 * 86_400)
        #expect(!screen.presenter.hasMeals)
    }

    // MARK: - Log meal and library

    /// The toolbar's Log Meal opens a meal on the day being looked at: now on today, midday on
    /// another day.
    @Test("Test Log Meal Opens A Meal On The Selected Day")
    func testLogMealOpensAMealOnTheSelectedDay() {
        let screen = makeScreen()
        screen.presenter.selectedDate = monday

        screen.presenter.onLogMealPressed()

        #expect(screen.router.shown == ["addMeal"])
        #expect(screen.router.addMealDelegates.first?.mealLog.dayKey == monday.dayKey)
        #expect(Calendar.current.component(.hour, from: screen.router.addMealDelegates.first?.mealLog.date ?? .distantPast) == 12)

        screen.presenter.selectedDate = Date()
        screen.presenter.onLogMealPressed()
        #expect(screen.router.addMealDelegates.last?.mealLog.dayKey == Date().dayKey)
    }

    /// Log Again copies a meal from any day to now, as a new meal with the same foods.
    @Test("Test Log Again Logs A Copy Of The Meal Now")
    func testLogAgainLogsACopyOfTheMealNow() async {
        let screen = makeScreen()
        let original = meal(id: "breakfast", hour: 8, calories: 300)

        screen.presenter.onLogAgainPressed(original)
        await TestManagers.eventually { !screen.interactor.addedMeals.isEmpty }

        let copy = screen.interactor.addedMeals.first
        #expect(copy?.mealId != original.mealId)
        #expect(copy?.dayKey == Date().dayKey)
        #expect(copy?.items.map(\.itemId) == original.items.map(\.itemId))
        #expect(screen.interactor.playedHaptics.map { "\($0)" } == ["success"])
    }

    /// From another day the copy lands on today, out of sight, so a toast says where it went.
    /// Logged again from today, the meal appears on screen and needs none.
    @Test("Test Log Again From Another Day Says Where The Meal Went")
    func testLogAgainFromAnotherDaySaysWhereTheMealWent() async {
        let past = makeScreen()
        past.presenter.selectedDate = monday
        past.presenter.onLogAgainPressed(meal(id: "breakfast", hour: 8, calories: 300))
        await TestManagers.eventually { !past.interactor.addedMeals.isEmpty }

        let today = makeScreen()
        today.presenter.selectedDate = Date()
        today.presenter.onLogAgainPressed(meal(id: "breakfast", hour: 8, calories: 300))
        await TestManagers.eventually { !today.interactor.addedMeals.isEmpty }

        #expect(past.interactor.shownToasts.map(\.message) == ["Logged again today."])
        #expect(today.interactor.shownToasts.isEmpty)
    }

    @Test("Test The Library Rows Open Foods And Recipes")
    func testTheLibraryRowsOpenFoodsAndRecipes() {
        let screen = makeScreen()

        screen.presenter.onFoodsPressed()
        screen.presenter.onRecipesPressed()

        #expect(screen.router.shown == ["foods", "recipes"])
    }

    // MARK: - The logger

    /// The foot's scanner and camera open the logger where they say they do.
    @Test("Test The Camera Opens The Logger On The Camera")
    func testTheCameraOpensTheLoggerOnTheCamera() {
        let screen = makeScreen()

        screen.presenter.onLogMealPressed(mode: .photo)

        #expect(screen.router.addMealDelegates.first?.opensOn == .photo)
    }

    /// A meal from the logger is there at once, but its plate waits for the logger to be out of the way.
    @Test("Test A Meal From The Logger Pours In Once The Logger Has Gone")
    func testAMealFromTheLoggerPoursInOnceTheLoggerHasGone() async throws {
        let screen = makeScreen(meals: [meal(id: "m1", hour: 9)])
        screen.presenter.onLogMealPressed()

        screen.router.addMealDelegates.first?.onLogged?("m1")
        #expect(screen.presenter.plates.first?.isFilled == false)

        #expect(await TestManagers.eventually { screen.presenter.plates.first?.isFilled == true })
    }
}

/// What the day's grid holds, and what a tap on an offer in it does.
@MainActor
extension NutritionPresenterTests {

    /// The meals go by the clock, whatever order they were logged in.
    @Test("Test The Plates Are The Day's Meals In Order")
    func testThePlatesAreTheDaysMealsInOrder() {
        let screen = makeScreen(meals: [meal(id: "dinner", hour: 19), meal(id: "breakfast", hour: 8)])

        #expect(screen.presenter.plates.map(\.id) == ["breakfast", "dinner"])
        #expect(screen.presenter.plates.allSatisfy { $0.isFilled })
    }

    /// An empty day offers all of the day before, and copies it at the times it was eaten.
    @Test("Test An Empty Day Offers The Day Before")
    func testAnEmptyDayOffersTheDayBefore() async throws {
        let screen = makeScreen()
        let sunday = try #require(Calendar.current.date(byAdding: .day, value: -1, to: monday))
        let eight = try #require(Calendar.current.date(bySettingHour: 8, minute: 15, second: 0, of: sunday))
        let breakfast = meal(id: "sunday", at: eight, items: [item(id: "oats", calories: 400)])
        screen.interactor.mealsByDayKey[sunday.dayKey] = [breakfast]

        let offer = try #require(screen.presenter.plates.first?.offer)
        #expect(screen.presenter.plates.count == 1)
        screen.presenter.onOfferPressed(offer)
        await TestManagers.eventually { !screen.interactor.addedMeals.isEmpty }

        let copy = try #require(screen.interactor.addedMeals.first)
        #expect(copy.mealId != "sunday")
        #expect(copy.dayKey == monday.dayKey)
        #expect(Calendar.current.dateComponents([.hour, .minute], from: copy.date) == DateComponents(hour: 8, minute: 15))
        // Something is logged now, so there is nothing more to offer.
        #expect(screen.presenter.plates.allSatisfy { $0.offer == nil })
    }

    /// The meal fills the plate that offered it, rather than a new one beside it: the id stays.
    @Test("Test An Offered Meal Fills Its Own Plate")
    func testAnOfferedMealFillsItsOwnPlate() async throws {
        let screen = makeScreen(date: Date())
        let lastWeek = try #require(Calendar.current.date(byAdding: .day, value: -7, to: Date()))
        screen.interactor.userMeals = [meal(id: "last-week", at: lastWeek, items: [item(id: "oats", calories: 400)])]

        let offered = try #require(screen.presenter.plates.first)
        #expect(offered.isFilled == false)
        let offer = try #require(offered.offer)
        // A second tap while the first is being saved logs nothing more.
        screen.presenter.onOfferPressed(offer)
        screen.presenter.onOfferPressed(offer)
        #expect(await TestManagers.eventually { screen.presenter.plates.first?.isFilled == true })

        #expect(screen.presenter.plates.map(\.id) == [offered.id])
        #expect(screen.interactor.addedMeals.count == 1)
        #expect(screen.interactor.addedMeals.first?.dayKey == Date().dayKey)
    }

    /// Last week's meals are only offered today.
    @Test("Test Another Day Offers No Meal From The Week Before")
    func testAnotherDayOffersNoMealFromTheWeekBefore() throws {
        let screen = makeScreen()
        let lastWeek = try #require(Calendar.current.date(byAdding: .day, value: -7, to: Date()))
        screen.interactor.userMeals = [meal(id: "last-week", at: lastWeek, items: [item(id: "oats", calories: 400)])]

        #expect(screen.presenter.plates.isEmpty)
    }

    /// A later day comes in from the right, an earlier one from the left.
    @Test("Test A Day Comes In From Its Own Side")
    func testADayComesInFromItsOwnSide() throws {
        let screen = makeScreen()
        let calendar = Calendar.current

        screen.presenter.onDayPicked(try #require(calendar.date(byAdding: .day, value: 2, to: monday)))
        #expect(screen.presenter.side == .trailing)
        screen.presenter.onDayPicked(monday)
        #expect(screen.presenter.side == .leading)
        screen.presenter.onDayPicked(Date())
        #expect(screen.presenter.isToday)
    }

    /// Hiding food details leaves a plate its name and time, whatever the individual switches say.
    @Test("Test Hiding Details Overrides The Individual Toggles")
    func testHidingDetailsOverridesTheIndividualToggles() {
        var settings = FoodLogSettings(authorId: "user-1")
        settings.hideFoodDetails = true
        settings.showCaloriesInTimeline = true
        settings.showMacrosInTimeline = true

        #expect(makeScreen(settings: settings).presenter.mealPlateShows == MealPlate.Shows(
            time: true, foods: false, calories: false, macros: false
        ))
    }
}
