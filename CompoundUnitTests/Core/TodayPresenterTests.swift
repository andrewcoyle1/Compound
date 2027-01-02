//
//  TodayPresenterTests.swift
//  CompoundUnitTests
//

import Testing
import Foundation
import SwiftUI
@testable import Compound

/// Today: the user's own workout, food, weigh-in and whatever is due this week.
@MainActor
struct TodayPresenterTests {

    /// Internal rather than private so `WeeklyReviewTests` can share the doubles.
    final class Interactor: SpyGlobalInteractor, TodayInteractor {
        var agenda: TrainingHabitAgenda?
        func trainingAgenda(now: Date) -> TrainingHabitAgenda? { agenda }
        private(set) var movedToTomorrow = 0
        func moveTrainingToTomorrow() async { movedToTomorrow += 1 }
        var canReadSleep = true
        var sleepAnswer: SleepAnswer?
        func answerAboutSleep(_ answer: SleepAnswer) { sleepAnswer = answer }
        var sleepError: Error?
        func requestSleep() async throws { if let sleepError { throw sleepError } }
        private(set) var nightsRead = 0
        func readLastNight(now: Date) async { nightsRead += 1 }
        var news: WhatsNews?
        private(set) var newsShown: [Date] = []
        func whatsNews(now: Date) -> WhatsNews? { news }
        func noteWhatsNewShown(now: Date) { newsShown.append(now) }
        func markWhatsNewTold() { news = nil }
        var mayOfferTips = false
        func mayOfferTips(now: Date) -> Bool { mayOfferTips }
        private(set) var tipsDue: Set<AppTip> = []
        private(set) var tipsRetired: [AppTip] = []
        func setTip(_ tip: AppTip, isDue: Bool) { if isDue { tipsDue.insert(tip) } else { tipsDue.remove(tip) } }
        func retireTip(_ tip: AppTip) { tipsRetired.append(tip) }
        var hasWidget = false
        func hasWhatsNextWidget() async -> Bool { hasWidget }
        var weekNote: WeekNote?
        func weekNote(now: Date) -> WeekNote? { weekNote }
        func markWeekNoteTold(_ note: WeekNote) { weekNote = nil }
        var userId: String? = "me"
        var userImageUrl: String?
        var currentUser: UserModel? = DashboardFixture.user("me")
        var activeMesocycle: Mesocycle?
        var endedBlock: EndedBlock?
        var workoutSessions: [WorkoutSessionModel] = []

        /// The mesocycle followed from the start of time, so every fixture session counts.
        var activeMesocycleRun: MesocycleSchedule.Run? {
            activeMesocycle.map { MesocycleSchedule.Run(mesocycle: $0, startedAt: .distantPast) }
        }
        var activeSession: WorkoutSessionModel?
        var draftMeal: MealLogModel?
        var bodyMeasurements: [BodyMeasurementEntry] = []
        var checkInState: CheckInState = .notDue
        /// Older than any week a test checks in for.
        var currentDietPlan: DietPlan? = DietPlan.fixture(createdAt: .distantPast, days: [])
        var openLoggingBreak: LoggingBreak?
        var endBreakError: Error?
        private(set) var endedBreakCount = 0
        func endLoggingBreak() async throws {
            if let endBreakError { throw endBreakError }
            endedBreakCount += 1
            openLoggingBreak = nil
        }
        var totals: DailyMacroTarget?
        /// Every day's, in the diet plan.
        var target: DailyMacroTarget? {
            didSet { currentDietPlan = target.map { .fixture(createdAt: .distantPast, days: Array(repeating: $0, count: 7)) } }
        }
        var skipError: Error?
        private(set) var totalsDayKeys: [String] = []
        private(set) var deletedDraftCount = 0
        private(set) var startedBlankCount = 0
        private(set) var skippedWeeks: [Date] = []

        // MARK: - ReminderOfferInteractor
        var privateUserSettings = PrivateUserSettings()
        var weeklyStreak = WeeklyStreak.fixture(weeks: 0)
        func canRequestNotificationAuthorisation() async -> Bool { false }
        func requestPushAuthorisation() async throws -> Bool { true }
        func setMealReminders(isEnabled: Bool) async throws { }
        func setStreakReminder(isEnabled: Bool) async throws { }

        func startBlankWorkout() async throws { startedBlankCount += 1 }
        func deleteActiveSession() throws { activeSession = nil }
        func deleteDraftMeal() throws {
            deletedDraftCount += 1
            draftMeal = nil
        }
        func getDailyTotals(dayKey: String) throws -> DailyMacroTarget {
            totalsDayKeys.append(dayKey)
            guard let totals else { throw DashboardTestError.failed }
            return totals
        }
        func markCheckInSkipped(weekStart: Date) async throws {
            if let skipError { throw skipError }
            skippedWeeks.append(weekStart)
        }

        // MARK: - A day of food that looks short
        var nutritionStrategySettings = NutritionStrategySettings(authorId: "me")
        private(set) var annotations: [String: NutritionDayAnnotation] = [:]
        var annotationError: Error?
        var foodDays: FoodDays { FoodDays(meals: userMeals, annotations: Array(annotations.values)) { _ in 2_600 } }
        func saveNutritionDayAnnotations(_ new: [NutritionDayAnnotation]) async throws {
            if let annotationError { throw annotationError }
            for annotation in new { annotations[annotation.dayKey] = annotation.isEmpty ? nil : annotation }
        }
        func saveMeal(_ meal: MealLogModel) async throws { userMeals.append(meal) }
        func deleteMealAndSync(id: String, dayKey: String, authorId: String) async throws { userMeals.removeAll { $0.mealId == id } }

        // MARK: - Setting up
        var isTrainingOnly = false
        func setTrainingOnly(_ isOn: Bool) async { isTrainingOnly = isOn }
        var firstLog: FirstLog?
        func takeFirstLog() -> FirstLog? {
            defer { firstLog = nil }
            return firstLog
        }
        private(set) var setUpCompleteCount = 0
        var setUpError: Error?
        func saveOnboardingComplete() async throws {
            if let setUpError { throw setUpError }
            setUpCompleteCount += 1
            currentUser?.markDidCompleteOnboarding()
        }

        // MARK: - Checklist
        var userMeals: [MealLogModel] = []
        var currentGoal: WeightGoal?
        var stepsHistory: [StepsModel] = []
        private(set) var stepSyncCount = 0
        func syncStepsFromHealthKit(fromScratch: Bool) async { stepSyncCount += 1 }
        func canRequestHealthDataAuthorisation() -> Bool { false }
        func requestHealthKitAuthorisation(for scope: HealthDataScope) async throws { }
        var analyticsSettings = AnalyticsSettings(authorId: "me")
        private(set) var savedAnalyticsSettings: [AnalyticsSettings] = []
        func saveAnalyticsSettings(_ settings: AnalyticsSettings) async throws {
            savedAnalyticsSettings.append(settings)
            analyticsSettings = settings
        }
        var stravaIsConnected = false
        var isRacePlanOffered = false
        var racePlan: RacePlan?
        var cardioSessions: [CardioSession] = []
        var followingWorkoutSessions: [WorkoutSessionModel] = []
        var followingUsers: [UserModel] = []
    }

    /// `showDevSettingsView()` is declared unguarded: the test target builds without `-DDEV`.
    final class Router: TodayRouter {
        func showWeekNoteView(delegate: WeekNoteDelegate) { shown.append("weekNote") }
        private(set) var habitPages: [HabitSetUpPage] = []
        func showHabitSetUpView(delegate: HabitSetUpDelegate) { habitPages.append(delegate.page) }
        private(set) var coachContexts: [CoachContext] = []
        func showCoach(context: CoachContext) { coachContexts.append(context) }
        let router: AnyRouter = TestRouting.anyRouter
        private(set) var shown: [String] = []
        private(set) var alertTitles: [String] = []
        private(set) var addMealDelegates: [AddMealDelegate] = []

        private(set) var planSessions: [RacePlanSessionDelegate] = []
        func showRacePlanView() { shown.append("racePlan") }
        func showMakeRacePlanView() { shown.append("makeRacePlan") }
        func showRacePlanWeekView(weekId: String) { shown.append("racePlanWeek") }
        func showRacePlanSessionView(delegate: RacePlanSessionDelegate) {
            shown.append("racePlanSession")
            planSessions.append(delegate)
        }
        func showRacePlanMoveView(delegate: RacePlanSessionDelegate) {
            shown.append("racePlanMove")
            planSessions.append(delegate)
        }
        func showRacePlanProposalView() { shown.append("racePlanProposal") }

        func showWhatsNewView(delegate: WhatsNewDelegate) { shown.append("whatsNew") }
        func showAddWidgetView() { shown.append("addWidget") }
        func showDevSettingsView() { shown.append("devSettings") }
        func showProfileViewZoom(transitionId: String?, namespace: Namespace.ID) { shown.append("profile") }
        func showWorkoutTrackerView() { shown.append("workoutTracker") }
        func showMesocycleLibraryView() { shown.append("programs") }
        func showMesocycleLibraryView(delegate: MesocycleLibraryDelegate) { shown.append(delegate.isPicking ? "pickProgram" : "programs") }
        func showBlockEndView() { shown.append("blockEnd") }
        func showLogWeightView() { shown.append("logWeight") }
        private(set) var onShortDayGone: (() -> Void)?
        func showShortDayView(presenter: TodayPresenter, reading: ShortDayReading, onGone: @escaping () -> Void) {
            shown.append("shortDay")
            onShortDayGone = onGone
        }
        func showScaleWeightView(delegate: ScaleWeightDelegate, themeColor: Color?) { shown.append("scaleWeight") }
        func showMealDetailView(delegate: MealDetailDelegate) { shown.append("mealDetail") }
        func showWeekStoryView(delegate: WeekStoryDelegate) {
            switch delegate.week {
            case .checkIn: shown.append("checkIn")
            case .past: shown.append("weeklyReview")
            }
        }
        func showWorkoutSessionDetailView(delegate: WorkoutSessionDetailDelegate) { shown.append("sessionDetail") }
        func showWorkoutTemplateDetailView(delegate: WorkoutTemplateDetailDelegate) { shown.append("templateDetail") }
        func showStepsView(delegate: StepsDelegate, themeColor: Color?) { shown.append("steps") }
        func showAboutYouView() { shown.append("aboutYou") }
        func showGymPickView() { shown.append("gymPick") }
        func showAuthView() { shown.append("auth") }
        func showTrainingOnlyView() { shown.append("trainingOnly") }
        private(set) var planDelegates: [YourPlanDelegate] = []
        func showYourPlanView(delegate: YourPlanDelegate) { planDelegates.append(delegate) }
        func showIntegrationsView(delegate: IntegrationsDelegate) { shown.append("integrations") }
        func showAddMealView(delegate: AddMealDelegate) {
            shown.append("addMeal")
            addMealDelegates.append(delegate)
        }
        func showAlert(title: String, error: Error) { alertTitles.append(title) }
        func showAlert(title: String, subtitle: String?, buttons: (@Sendable () -> AnyView)?) { alertTitles.append(title) }
        func showSimpleAlert(title: String, subtitle: String?) { alertTitles.append(title) }
        func showConfirmationDialog(title: String, subtitle: String?, buttons: (@Sendable () -> AnyView)?) { alertTitles.append(title) }
    }

    private struct Screen {
        let presenter: TodayPresenter
        let interactor: Interactor
        let router: Router
        let delegate = TodayDelegate()
    }

    private func makeScreen() -> Screen {
        let interactor = Interactor()
        let router = Router()
        return Screen(presenter: TodayPresenter(interactor: interactor, router: router), interactor: interactor, router: router)
    }

    // MARK: Workout

    @Test("Test There Is No Todays Workout Without A Program")
    func testThereIsNoTodaysWorkoutWithoutAMesocycle() {
        let screen = makeScreen()

        #expect(screen.presenter.hasActiveMesocycle == false)
        #expect(screen.presenter.todaysWorkoutTemplate == nil)
    }

    /// With a mesocycle running, the card offers the next day plan in the rotation.
    @Test("Test An Active Program Offers Todays Workout")
    func testAnActiveMesocycleOffersTodaysWorkout() {
        let screen = makeScreen()
        let template = WorkoutTemplateModel(
            id: "push",
            authorId: "me",
            name: "Push",
            exercises: [WorkoutTemplateExercise(exercise: .mock, setRestTimers: false)]
        )
        screen.interactor.activeMesocycle = Mesocycle(
            id: "program-1", authorId: "me", name: "Base", icon: "dumbbell", colour: "#FF0000", workoutTemplates: [template]
        )

        #expect(screen.presenter.hasActiveMesocycle)
        #expect(screen.presenter.todaysWorkoutTemplate?.id == "push")
    }

    /// Without a plan the card still offers a workout: an empty one, straight into the tracker.
    @Test("Test Start Empty Workout Starts One And Opens The Tracker")
    func testStartEmptyWorkoutStartsOneAndOpensTheTracker() async {
        let screen = makeScreen()

        screen.presenter.onStartEmptyWorkoutPressed()

        #expect(await TestManagers.eventually { screen.router.shown == ["workoutTracker"] })
        #expect(screen.interactor.startedBlankCount == 1)
    }

    @Test("Test Starting With A Workout Running Asks First")
    func testStartingWithAWorkoutRunningAsksFirst() async {
        let screen = makeScreen()
        screen.interactor.activeSession = WorkoutSessionModel(authorId: "me", name: "Live", dateCreated: .now, exercises: [])

        screen.presenter.onStartEmptyWorkoutPressed()
        try? await Task.sleep(for: .milliseconds(100))

        #expect(screen.router.alertTitles == ["Active Workout"])
        #expect(screen.interactor.startedBlankCount == 0)
    }

    // MARK: Sleep

    @Test("Sleep is asked about for one day, and a yes is said back")
    func sleepOffer() async {
        let screen = makeScreen()
        #expect(!screen.presenter.offersSleep)

        screen.interactor.sleepAnswer = .asked(day: Date().addingTimeInterval(-86_400))
        #expect(!screen.presenter.offersSleep, "Left alone, it goes")

        screen.interactor.sleepAnswer = .asked(day: Date())
        #expect(screen.presenter.offersSleep)

        await screen.presenter.onReadSleepPressed()
        #expect(!screen.presenter.offersSleep)
        #expect(screen.presenter.saysSleepIsOn)
        #expect(screen.interactor.nightsRead == 1)
    }

    @Test("A sheet that couldn't come up leaves the question, and No Thanks ends it")
    func sleepOfferFailsOrEnds() async {
        let screen = makeScreen()
        screen.interactor.sleepAnswer = .asked(day: Date())
        screen.interactor.sleepError = URLError(.unknown)

        await screen.presenter.onReadSleepPressed()
        #expect(screen.presenter.offersSleep)
        #expect(screen.router.alertTitles == ["Unable to Access Apple Health"])

        screen.presenter.onNoSleepPressed()
        #expect(!screen.presenter.offersSleep)
        #expect(!screen.presenter.saysSleepIsOn)
    }

    // MARK: Nutrition

    /// Read live from the meal log and the diet plan, so what changes anywhere shows at once.
    @Test("Test Appearing Loads Todays Nutrition Totals And Target")
    func testAppearingLoadsTodaysNutritionTotalsAndTarget() {
        let screen = makeScreen()
        screen.interactor.totals = DailyMacroTarget(calories: 900, proteinGrams: 50, carbGrams: 80, fatGrams: 30)
        screen.interactor.target = DailyMacroTarget.mock

        screen.presenter.onViewAppear(delegate: screen.delegate)

        #expect(screen.presenter.nutritionTotals?.calories == 900)
        #expect(screen.presenter.nutritionTarget?.calories == DailyMacroTarget.mock.calories)
        #expect(Set(screen.interactor.totalsDayKeys) == [Date().dayKey])
    }

    @Test("Test A Failed Totals Read Leaves The Card Empty")
    func testAFailedTotalsReadLeavesTheCardEmpty() {
        let screen = makeScreen()
        screen.interactor.totals = nil

        screen.presenter.onViewAppear(delegate: screen.delegate)

        #expect(screen.presenter.nutritionTotals == nil)
    }

    @Test("Test Logging A Meal Opens A New Meal For Today")
    func testLoggingAMealOpensANewMealForToday() {
        let screen = makeScreen()

        screen.presenter.onLogMealPressed()

        #expect(screen.router.shown == ["addMeal"])
        #expect(screen.router.addMealDelegates.first?.mealLog.authorId == "me")
        #expect(screen.router.addMealDelegates.first?.mealLog.dayKey == Date().dayKey)
    }

    /// A half-finished meal is unsaved work, so the user is asked before a second one starts.
    @Test("Test A Draft Meal Asks Before Starting Another")
    func testADraftMealAsksBeforeStartingAnother() {
        let screen = makeScreen()
        screen.interactor.draftMeal = MealLogModel(authorId: "me", dayKey: Date().dayKey, date: Date(), items: [])

        screen.presenter.onLogMealPressed()

        #expect(screen.router.alertTitles == ["Draft Meal"])
        #expect(screen.router.shown.isEmpty)
        #expect(screen.interactor.deletedDraftCount == 0)
    }

    @Test("Test Logging A Meal Does Nothing Without A Signed In User")
    func testLoggingAMealDoesNothingWithoutASignedInUser() {
        let screen = makeScreen()
        screen.interactor.currentUser = nil

        screen.presenter.onLogMealPressed()

        #expect(screen.router.shown.isEmpty)
    }

    // MARK: Weigh-in

    /// The latest live entry with a weight, in the user's unit; deleted and weightless entries skip.
    @Test("Test The Weigh In Card Shows The Latest Weight")
    func testTheWeighInCardShowsTheLatestWeight() {
        let screen = makeScreen()
        #expect(screen.presenter.latestWeightText == nil)

        screen.interactor.bodyMeasurements = [
            BodyMeasurementEntry(authorId: "me", weightKg: 80, date: DashboardFixture.date(day: 1)),
            BodyMeasurementEntry(authorId: "me", weightKg: 79.5, date: DashboardFixture.date(day: 3)),
            BodyMeasurementEntry(authorId: "me", weightKg: 70, date: DashboardFixture.date(day: 4), deletedAt: .now),
            BodyMeasurementEntry(authorId: "me", date: DashboardFixture.date(day: 5))
        ]

        #expect(screen.presenter.latestWeightText == Format.weight(kg: 79.5, unit: WeightUnitPreference.kilograms))
        #expect(screen.presenter.latestWeighInDate == DashboardFixture.date(day: 3))
        #expect(screen.presenter.hasWeighedInToday == false)
    }

    @Test("Test Log Weight Opens The Weight Logger")
    func testLogWeightOpensTheWeightLogger() {
        let screen = makeScreen()

        screen.presenter.onLogWeightPressed()

        #expect(screen.router.shown == ["logWeight"])
    }

    /// The weigh-in row opens the weight history, as the workout card opens the workout.
    @Test("Test Tapping The Weigh-In Opens Scale Weight")
    func testTappingTheWeighInOpensScaleWeight() {
        let screen = makeScreen()

        screen.presenter.onWeighInPressed()

        #expect(screen.router.shown == ["scaleWeight"])
    }

    // MARK: Weekly check-in

    @Test("Test A Due Check In Is Offered And Opens")
    func testADueCheckInIsOfferedAndOpens() {
        let screen = makeScreen()
        let weekStart = DashboardFixture.date(day: 2)
        screen.interactor.checkInState = .due(weekStart: weekStart)

        screen.presenter.onViewAppear(delegate: screen.delegate)
        #expect(screen.presenter.dueCheckInWeekStart == weekStart)

        screen.presenter.onStartCheckInPressed()
        #expect(screen.router.shown == ["checkIn"])
    }

    /// A plan made this week has nothing to look back on yet.
    @Test("Test A Check In Waits For A Plan Older Than Its Week")
    func testACheckInWaitsForAPlanOlderThanItsWeek() {
        let screen = makeScreen()
        screen.interactor.checkInState = .due(weekStart: DashboardFixture.date(day: 2))
        screen.interactor.currentDietPlan = .fixture(createdAt: DashboardFixture.date(day: 4))

        screen.presenter.onViewAppear(delegate: screen.delegate)

        #expect(screen.presenter.dueCheckInWeekStart == nil)
    }

    /// Changing the plan on the day the check-in is due makes a new plan, and the week is still there to go over.
    @Test("A plan changed this week doesn't take the check-in away")
    func aChangedPlanKeepsTheCheckIn() {
        let screen = makeScreen()
        let monday = DashboardFixture.date(day: 2)
        screen.interactor.checkInState = .due(weekStart: monday)
        let old = DietPlan.fixture(createdAt: monday.addingDays(-20))
        let changed = Array(repeating: DailyMacroTarget(calories: 1_900, proteinGrams: 150, carbGrams: 180, fatGrams: 60), count: 7)
        let today = monday.addingTimeInterval(36_000)
        screen.interactor.currentDietPlan = DietPlan.fixture(createdAt: today, days: changed).replacing(old, from: today.dayKey)

        #expect(screen.presenter.dueCheckInWeekStart == monday)
    }

    /// Nothing tells the screen that midnight has passed, so it must not hold on to what yesterday was.
    @Test("Left open overnight, Today shows the new day's target and the check-in that has come due")
    func leftOpenOvernight() {
        let interactor = Interactor()
        let sunday = Calendar.current.date(from: DateComponents(year: 2027, month: 3, day: 7, hour: 22)) ?? .distantPast
        interactor.currentDietPlan = .fixture(createdAt: .distantPast, days: (1...7).map {
            DailyMacroTarget(calories: Double($0) * 100, proteinGrams: 0, carbGrams: 0, fatGrams: 0)
        })
        var now = sunday
        let presenter = TodayPresenter(interactor: interactor, router: Router(), defaults: TestManagers.scratchDefaults(), now: { now })
        presenter.onViewAppear(delegate: TodayDelegate())
        #expect(presenter.nutritionTarget?.calories == 700)
        #expect(presenter.dueCheckInWeekStart == nil)

        now = sunday.addingTimeInterval(9 * 3_600)
        let monday = Calendar.current.startOfDay(for: now)
        interactor.checkInState = .due(weekStart: monday)

        #expect(presenter.nutritionTarget?.calories == 100)
        #expect(presenter.dueCheckInWeekStart == monday)
    }

    /// Skipping hides the card at once and puts it back if the write fails.
    @Test("Test A Failed Skip Puts The Check In Back")
    func testAFailedSkipPutsTheCheckInBack() async {
        let screen = makeScreen()
        let weekStart = DashboardFixture.date(day: 2)
        screen.interactor.checkInState = .due(weekStart: weekStart)
        screen.interactor.skipError = DashboardTestError.failed
        screen.presenter.onViewAppear(delegate: screen.delegate)

        screen.presenter.onSkipCheckInPressed()
        #expect(screen.presenter.dueCheckInWeekStart == nil)

        #expect(await TestManagers.eventually { screen.presenter.dueCheckInWeekStart == weekStart })
    }

    @Test("Test Appearing And Disappearing Are Tracked")
    func testAppearingAndDisappearingAreTracked() {
        let screen = makeScreen()

        screen.presenter.onViewAppear(delegate: screen.delegate)
        screen.presenter.onViewDisappear(delegate: screen.delegate)

        #expect(screen.interactor.trackedScreenEventNames == ["TodayView_Appear"])
        // Totals are read live rather than loaded on appear, so a missing total logs nothing.
        #expect(screen.interactor.trackedEventNames == ["TodayView_Disappear"])
    }

    // MARK: Streak reminder offer

    /// `ReminderOfferFlow.offerStreakReminderIfNeeded()` had no caller before this — decision 7c
    /// wires it to Today's appear, which is where the streak is seen to have grown.
    @Test("Test Reaching A Two Week Streak Offers The Reminder On Appear")
    func testReachingATwoWeekStreakOffersTheReminderOnAppear() {
        let key = ReminderOfferFlow.Offer.streakReminder.shownKey
        UserDefaults.standard.removeObject(forKey: key)
        defer { UserDefaults.standard.removeObject(forKey: key) }

        let screen = makeScreen()
        screen.interactor.weeklyStreak = .fixture(weeks: 2)

        screen.presenter.onViewAppear(delegate: screen.delegate)

        #expect(screen.router.alertTitles == [String(localized: "Streak Reminder")])
    }

    @Test("Test The Offer Waits For The Opening")
    func testTheOfferWaitsForTheOpening() {
        let key = ReminderOfferFlow.Offer.streakReminder.shownKey
        UserDefaults.standard.removeObject(forKey: key)
        defer { UserDefaults.standard.removeObject(forKey: key) }

        let screen = makeScreen()
        screen.interactor.weeklyStreak = .fixture(weeks: 2)

        screen.presenter.onViewAppear(delegate: screen.delegate, isOpeningDone: false)
        #expect(screen.router.alertTitles.isEmpty)

        screen.presenter.onOpeningFinished()
        #expect(screen.router.alertTitles == [String(localized: "Streak Reminder")])
    }

    /// Below the two-week threshold, or already answered, nothing is offered.
    @Test("Test Below Threshold Or Already Answered Offers Nothing")
    func testBelowThresholdOrAlreadyAnsweredOffersNothing() {
        let key = ReminderOfferFlow.Offer.streakReminder.shownKey
        UserDefaults.standard.removeObject(forKey: key)
        defer { UserDefaults.standard.removeObject(forKey: key) }

        let screen = makeScreen()
        screen.interactor.weeklyStreak = .fixture(weeks: 1)
        screen.presenter.onViewAppear(delegate: screen.delegate)
        #expect(screen.router.alertTitles.isEmpty)

        let answeredScreen = makeScreen()
        answeredScreen.interactor.weeklyStreak = .fixture(weeks: 5)
        answeredScreen.interactor.privateUserSettings.socialPushStreakReminder = false
        answeredScreen.presenter.onViewAppear(delegate: answeredScreen.delegate)
        #expect(answeredScreen.router.alertTitles.isEmpty)
    }
}

extension DietPlan {
    /// A plan made on `createdAt`, everything else as in the mock.
    static func fixture(createdAt: Date, days: [DailyMacroTarget] = mock.days) -> DietPlan {
        DietPlan(
            planId: mock.planId,
            userId: "me",
            createdAt: createdAt,
            tdeeEstimate: mock.tdeeEstimate,
            preferredDiet: mock.preferredDiet,
            calorieFloor: mock.calorieFloor,
            trainingType: mock.trainingType,
            calorieDistribution: mock.calorieDistribution,
            proteinIntake: mock.proteinIntake,
            days: days
        )
    }
}
