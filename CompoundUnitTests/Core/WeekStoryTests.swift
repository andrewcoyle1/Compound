//
//  WeekStoryTests.swift
//  CompoundUnitTests
//

import Testing
import Foundation
import SwiftUI
@testable import Compound

/// The week's story: what it says of seven days, which chapters it has, and what the check-in inside it
/// asks and writes.
@MainActor
struct WeekStoryTests {

    // MARK: - Doubles

    private final class Interactor: SpyGlobalInteractor, WeekStoryInteractor {
        var currentUser: UserModel? = UserModel(userId: "me")
        var workoutSessions: [WorkoutSessionModel] = []
        var bodyMeasurements: [BodyMeasurementEntry] = []
        var userMeals: [MealLogModel] = []
        var allExercises: [ExerciseModel] = []
        var currentDietPlan: DietPlan?
        var currentGoal: WeightGoal?
        /// The check-in is due on Tuesday, which is the day the tests open it.
        var nutritionStrategySettings: NutritionStrategySettings = {
            var settings = NutritionStrategySettings(authorId: "me")
            settings.checkInWeekday = 3
            return settings
        }()
        var currentExpenditure: ExpenditureEstimate = .stub
        var targetProposal: TargetProposal?
        var proposedDietPlan: DietPlan?
        var adherenceNote: AdherenceNote?
        var openLoggingBreak: LoggingBreak?
        var annotations: [String: NutritionDayAnnotation] = [:]
        var foodDays: FoodDays { FoodDays(meals: userMeals, annotations: Array(annotations.values)) { _ in 2_600 } }
        /// Set to make the next write fail, which the story must not walk past.
        var saveError: Error?
        var completeError: Error?

        private(set) var savedAnnotations: [[NutritionDayAnnotation]] = []
        private(set) var savedMeasurements: [BodyMeasurementEntry] = []
        private(set) var completedWeekStarts: [Date] = []
        private(set) var acceptCount = 0
        private(set) var breakEvents: [String] = []

        func acceptTargetProposal() async throws {
            if let saveError { throw saveError }
            acceptCount += 1
        }
        func nutritionDayAnnotation(dayKey: String) -> NutritionDayAnnotation? { annotations[dayKey] }
        func saveNutritionDayAnnotations(_ annotations: [NutritionDayAnnotation]) async throws {
            if let saveError { throw saveError }
            savedAnnotations.append(annotations)
        }
        func saveBodyMeasurement(bodyMeasurement: BodyMeasurementEntry) async throws {
            if let saveError { throw saveError }
            savedMeasurements.append(bodyMeasurement)
        }
        func updateWeight(userId: String, weight: Double, weightUnitPreference: WeightUnitPreference) async throws { }
        func startLoggingBreak() async throws { breakEvents.append("start") }
        func endLoggingBreak() async throws { breakEvents.append("end") }
        func markCheckInCompleted(weekStart: Date) async throws {
            if let completeError { throw completeError }
            completedWeekStarts.append(weekStart)
        }
    }

    private final class Router: WeekStoryRouter {
        let router: AnyRouter = TestRouting.anyRouter
        private(set) var coachContexts: [CoachContext] = []
        private(set) var sharedItems: [[Any]] = []
        private(set) var alertTitles: [String] = []
        private(set) var shownErrors: [Error] = []
        func showCoach(context: CoachContext) { coachContexts.append(context) }
        func showShareSheet(items: [Any]) { sharedItems.append(items) }
        func showAlert(error: Error) { shownErrors.append(error) }
        func showAlert(title: String, subtitle: String?, buttons: (@Sendable () -> AnyView)?) { alertTitles.append(title) }
        func showSimpleAlert(title: String, subtitle: String?) { alertTitles.append(title) }
    }

    // MARK: - Fixtures

    private let calendar = Calendar.current
    private let weekStart = Date(timeIntervalSince1970: 1_798_416_000)

    /// Midday on Tuesday, December 29, 2026, so the seven finished days are December 22 to 28.
    private var now: Date { calendar.date(from: DateComponents(year: 2026, month: 12, day: 29, hour: 12)) ?? .distantPast }

    private func day(_ number: Int, hour: Int = 9) -> Date {
        calendar.date(from: DateComponents(year: 2026, month: 12, day: number, hour: hour)) ?? .distantPast
    }

    private func meal(_ number: Int, calories: Double = 2_400, protein: Double = 150) -> MealLogModel {
        let item = MealItemModel(
            itemId: UUID().uuidString, sourceType: .ingredient, sourceId: "x", displayName: "Food",
            amount: 1, unit: "serving", nutrients: NutrientMap([.calories: calories, .protein: protein])
        )
        return MealLogModel(authorId: "me", dayKey: day(number).dayKey, date: day(number), items: [item])
    }

    private func session(_ number: Int) -> WorkoutSessionModel {
        DashboardFixture.session(id: "\(number)", on: day(number))
    }

    private var targets: [DailyMacroTarget] {
        Array(repeating: DailyMacroTarget(calories: 2_450, proteinGrams: 150, carbGrams: 275, fatGrams: 75), count: 7)
    }

    private func story(sessions: [Int] = [], meals: [MealLogModel] = [], targets: [DailyMacroTarget]? = nil) -> WeekStory {
        let days = WeekStory.finishedDays(before: now, calendar: calendar)
        return WeekStory.build(
            WeekStory.Logs(sessions: sessions.map(session), meals: meals, userId: "me", targets: targets ?? self.targets),
            week: days.week,
            calendar: days.calendar
        )
    }

    /// Trained on three days, logged on every one but the 25th, and weighed in yesterday.
    private func makeInteractor() -> Interactor {
        let interactor = Interactor()
        interactor.workoutSessions = [22, 24, 27].map(session)
        interactor.userMeals = [22, 23, 24, 26, 27, 28].map { meal($0, protein: $0 == 23 ? 80 : 150) }
        interactor.bodyMeasurements = [
            BodyMeasurementEntry(authorId: "me", weightKg: 82.8, date: day(20)),
            BodyMeasurementEntry(authorId: "me", weightKg: 82.4, date: day(28))
        ]
        interactor.currentDietPlan = DietPlan(
            planId: "me", userId: "me", createdAt: day(1), tdeeEstimate: 2_700, preferredDiet: "balanced", calorieFloor: "standard",
            trainingType: "moderate", calorieDistribution: "even", proteinIntake: "moderate", days: targets
        )
        return interactor
    }

    private func start(
        _ interactor: Interactor, router: Router? = nil, past: Bool = false, defaults: UserDefaults? = nil
    ) -> WeekStoryPresenter {
        let now = now
        // Looking back goes by calendar week, which the fixture's seven days only fill when the week starts with them.
        let calendar = past ? WeekStory.finishedDays(before: now, calendar: calendar).calendar : calendar
        let presenter = WeekStoryPresenter(
            interactor: interactor, router: router ?? Router(), calendar: calendar, now: { now }, defaults: defaults ?? .standard
        )
        presenter.onViewAppear(delegate: WeekStoryDelegate(week: past ? .past(date: day(28)) : .checkIn(weekStart: weekStart)))
        return presenter
    }

    private var proposal: TargetProposal {
        TargetProposal(
            expenditureKcal: 2_640, currentTargetKcal: 2_450, proposedTargetKcal: 2_300,
            weeklyTrendChangeKg: -0.2, goalWeeklyChangeKg: -0.4, reason: .expenditureMoved
        )
    }

    // MARK: - The seven days

    @Test("Test A Check-In Reads The Seven Finished Days")
    func testFinishedDays() {
        let days = story().days
        #expect(days.count == 7)
        #expect(days.first?.dayKey == day(22).dayKey)
        #expect(days.last?.dayKey == day(28).dayKey)
    }

    @Test("A late check-in goes over the seven days before it was due, and an early one those before today", arguments: [
        // Due on Monday the 28th, yesterday; on Tuesday, today; and on Friday, still to come.
        (weekday: 2, first: 21), (weekday: 3, first: 22), (weekday: 6, first: 22)
    ])
    func checkInDays(weekday: Int, first: Int) {
        let interactor = makeInteractor()
        interactor.nutritionStrategySettings.checkInWeekday = weekday
        let days = start(interactor).story?.days ?? []
        #expect(days.map(\.dayKey) == (first...first + 6).map { day($0).dayKey })
    }

    @Test("Test Nine Tenths Of The Protein Target Counts As Reaching It")
    func testProteinDays() {
        let story = story(meals: [meal(22, protein: 135), meal(23, protein: 134), meal(24, protein: 150)])
        #expect(story.enoughProteinDays == 2)
        #expect(story.shortDays.map(\.dayKey) == [day(23).dayKey])
        #expect(self.story(meals: [meal(22)], targets: []).shortDays.isEmpty)
    }

    @Test("Test The Comparison Says Only What Happened")
    func testComparison() {
        let good = [meal(22), meal(24), meal(26)]
        let short = { (days: Int...) in days.map { self.meal($0, protein: 60) } }
        #expect(story(sessions: [22], meals: good).comparison == "You reached your protein on every day you logged.")
        #expect(story(sessions: [23, 27], meals: good + short(23, 27)).comparison == "All your short days were days you trained. Plan dinner for those.")
        #expect(story(sessions: [23], meals: good + short(23)).comparison == "Your short day was a day you trained. Plan dinner for those.")
        #expect(story(sessions: [22], meals: good + short(23)).comparison == "You reached your protein on the days you trained.")
        #expect(story(sessions: [23], meals: good + short(23, 27)).comparison == "1 of your 2 short days were days you trained.")
    }

    @Test("Test A Week With Next To Nothing In It Is Quiet")
    func testQuiet() {
        #expect(story(sessions: [22]).isQuiet)
        #expect(!story(sessions: [22, 24]).isQuiet)
        #expect(!story(meals: [meal(22)]).isQuiet)
    }

    // MARK: - The chapters

    @Test("Test A Full Week Has Every Chapter, And Looking Back Has No Target")
    func testChapters() {
        #expect(start(makeInteractor()).chapters == [.trained, .eaten, .weight, .together, .target])
        #expect(!start(makeInteractor(), past: true).chapters.contains(.target))
    }

    @Test("Test A Chapter With Nothing To Say Or Ask Is Left Out")
    func testChaptersLeftOut() {
        let interactor = Interactor()
        interactor.nutritionStrategySettings.weighInEnabled = false
        interactor.nutritionStrategySettings.fastingEnabled = false
        #expect(start(interactor).chapters == [.trained, .target])
        interactor.nutritionStrategySettings.weighInEnabled = true
        #expect(start(interactor).chapters == [.trained, .weight, .target])
    }

    @Test("Test A Fast Check-In Opens At Its First Question")
    func testFastCheckIn() {
        let interactor = makeInteractor()
        interactor.nutritionStrategySettings.fastCheckIn = true
        #expect(start(interactor).chapter == .eaten)

        // Every day logged and none of them low, and weighed in yesterday: nothing to ask but the target.
        interactor.userMeals.append(meal(25))
        #expect(start(interactor).chapter == .target)

        interactor.userMeals.append(meal(21))
        interactor.bodyMeasurements = [BodyMeasurementEntry(authorId: "me", weightKg: 82.8, date: day(20))]
        #expect(start(interactor).chapter == .weight)
    }

    @Test("Test A Fast Check-In Asks Only About Days Under Half Of What Is Burned")
    func testSuspiciousDays() {
        let interactor = makeInteractor()
        interactor.userMeals[3] = meal(26, calories: 900)
        #expect(start(interactor).incompleteQuestionDays.map(\.dayKey) == [day(23).dayKey])
        interactor.nutritionStrategySettings.fastCheckIn = true
        #expect(start(interactor).incompleteQuestionDays.map(\.dayKey) == [day(26).dayKey])
        interactor.nutritionStrategySettings.partialLoggingEnabled = false
        #expect(start(interactor).incompleteQuestionDays.isEmpty)
    }

    @Test("Test Yesterday Is Asked About When It Looks Short, And No Day Twice")
    func testShortYesterday() async throws {
        let defaults = UserDefaults(suiteName: "week-story-\(UUID().uuidString)") ?? .standard
        let interactor = makeInteractor()
        interactor.nutritionStrategySettings.fastCheckIn = true
        // Over half of what is burned, and under 60% of what they log.
        interactor.userMeals = (10...27).map { meal($0) } + [meal(28, calories: 1_350)]
        let presenter = start(interactor, defaults: defaults)
        #expect(presenter.incompleteQuestionDays.map(\.dayKey) == [day(28).dayKey])

        // Finished without marking it, so Today doesn't ask either.
        presenter.onFinishPressed()
        #expect(await TestManagers.eventually { presenter.isCompleted })
        #expect(ShortDayAnswers(defaults: defaults, userId: "me").isAnswered(day(28).dayKey))
        #expect(start(interactor, defaults: defaults).incompleteQuestionDays.isEmpty)
    }

    @Test("Test A Day Already Said To Be Everything Isn't Asked About Again")
    func testAnsweredDay() {
        let interactor = makeInteractor()
        interactor.nutritionStrategySettings.fastCheckIn = true
        interactor.userMeals[3] = meal(26, calories: 900)
        #expect(start(interactor).incompleteQuestionDays.count == 1)
        interactor.annotations[day(26).dayKey] = NutritionDayAnnotation(dayKey: day(26).dayKey, authorId: "me", isFastingDay: true)
        #expect(start(interactor).incompleteQuestionDays.isEmpty)
    }

    @Test("Test It Turns By Itself, But Never Past A Question Or The End")
    func testTurning() {
        let presenter = start(makeInteractor())
        #expect(presenter.turnsByItself)
        presenter.onNextPressed()
        #expect(presenter.chapter == .eaten)
        #expect(!presenter.turnsByItself)

        let past = start(makeInteractor(), past: true)
        past.onNextPressed()
        #expect(past.turnsByItself)
        past.onChapterPicked(.together)
        #expect(!past.turnsByItself)
        past.onBackPressed()
        #expect(past.chapter == .weight)
        #expect(!past.isMovingOn)
    }

    @Test("Test A Chapter's Time Running Out Never Turns The One A Tap Opened")
    func testTimePassedAfterATap() {
        let interactor = makeInteractor()
        let past = start(interactor, past: true)
        past.onNextPressed()
        let shown = past.chapter
        past.onTimePassed(on: .trained)
        #expect(past.chapter == shown)
        past.onTimePassed(on: shown)
        #expect(past.chapter != shown)

        // The last one was picked as the one before it ran out: the check-in is not finished by itself.
        let checkIn = start(interactor)
        checkIn.onChapterPicked(.target)
        checkIn.onTimePassed(on: .weight)
        checkIn.onTimePassed(on: .target)
        #expect(checkIn.chapter == .target)
        #expect(!checkIn.isSaving)
    }

    // MARK: - The answers

    @Test("Test Only The Days That Changed Are Saved")
    func testSavingAnswers() async throws {
        let interactor = makeInteractor()
        let presenter = start(interactor)
        presenter.onNextPressed()
        let short = try #require(presenter.incompleteQuestionDays.first)
        let missing = try #require(presenter.fastQuestionDay)
        #expect(missing.dayKey == day(25).dayKey)

        presenter.onDayPressed(short)
        presenter.onFastAnswered(missing, isFast: true)
        presenter.onNextPressed()

        #expect(await TestManagers.eventually { presenter.chapter == .weight })
        let saved = try #require(interactor.savedAnnotations.first)
        #expect(saved.map(\.dayKey) == [short.dayKey, missing.dayKey])
        #expect(saved.map(\.isPartiallyLogged) == [true, false])
        #expect(saved.map(\.isFastingDay) == [false, true])

        // Nothing changed since, so nothing is written again.
        presenter.onBackPressed()
        presenter.onNextPressed()
        #expect(interactor.savedAnnotations.count == 1)
    }

    @Test("Test What Was Answered Before Is Shown")
    func testExistingAnnotations() {
        let interactor = makeInteractor()
        interactor.annotations[day(23).dayKey] = NutritionDayAnnotation(dayKey: day(23).dayKey, authorId: "me", isPartiallyLogged: true, isFastingDay: false)
        interactor.annotations[day(25).dayKey] = NutritionDayAnnotation(dayKey: day(25).dayKey, authorId: "me", isPartiallyLogged: false, isFastingDay: true)
        let presenter = start(interactor)
        #expect(presenter.incompleteDays == [day(23).dayKey])
        #expect(presenter.fasts == [day(25).dayKey: true])
    }

    @Test("Test A Failed Save Stays On The Question")
    func testAFailedSave() async throws {
        let interactor = makeInteractor()
        interactor.saveError = DashboardTestError.failed
        let presenter = start(interactor)
        presenter.onNextPressed()
        presenter.onDayPressed(try #require(presenter.incompleteQuestionDays.first))
        presenter.onNextPressed()

        #expect(await TestManagers.eventually { interactor.trackedEventNames.contains("WeekStoryView_Save_Fail") })
        #expect(presenter.chapter == .eaten)
        #expect(!presenter.isSaving)
    }

    @Test("Test A Weigh-In Is Asked For When The Last Is Over Three Days Old")
    func testWeighIn() async {
        let interactor = makeInteractor()
        #expect(!start(interactor).asksForWeighIn)

        interactor.bodyMeasurements = [
            BodyMeasurementEntry(authorId: "me", weightKg: 82.8, date: day(18)),
            BodyMeasurementEntry(authorId: "me", weightKg: 82.6, date: day(24))
        ]
        let presenter = start(interactor)
        #expect(presenter.asksForWeighIn)
        #expect(presenter.weight == 82.6)

        presenter.weight = 82.1
        presenter.onLogWeightPressed()
        #expect(await TestManagers.eventually { !presenter.asksForWeighIn })
        #expect(interactor.savedMeasurements.map(\.weightKg) == [82.1])
    }

    // MARK: - The target

    @Test("Test The Last Chapter Says What Happens To The Target")
    func testTarget() {
        let interactor = makeInteractor()
        let presenter = start(interactor)
        #expect(presenter.target == .same)

        interactor.currentExpenditure = ExpenditureEstimate.stub.with(source: .prior)
        #expect(presenter.target == .learning)
        #expect(presenter.learningDays.count == 21)
        #expect(presenter.learningDays.filter { $0 }.count == 6)

        let note = AdherenceNote(targetKcal: 2_450, recentIntakeKcal: 2_730, weeklyTrendChangeKg: 0.1, goalWeeklyChangeKg: -0.4)
        interactor.adherenceNote = note
        #expect(presenter.target == .overTarget(note))

        interactor.targetProposal = proposal
        #expect(presenter.target == .change(proposal))
    }

    /// The check-in was put off to Wednesday and took a new target, and the next one is on time.
    @Test("A target under a week old isn't said to fit", arguments: [(daysAgo: 5, isNew: true), (daysAgo: 7, isNew: false)])
    func testNewTarget(daysAgo: Int, isNew: Bool) {
        let interactor = makeInteractor()
        interactor.currentDietPlan = DietPlan(
            planId: "me", userId: "me", createdAt: now.addingTimeInterval(Double(-daysAgo) * 86_400), tdeeEstimate: 2_700,
            preferredDiet: "balanced", calorieFloor: "standard", trainingType: "moderate", calorieDistribution: "even",
            proteinIntake: "moderate", days: targets
        )
        let presenter = start(interactor)
        #expect(presenter.target == .same)
        #expect(presenter.sameText == (isNew
            ? "Your target is less than a week old, so it stays for now."
            : "Your target still fits what you burn. Nothing needs to change."))
    }

    @Test("Test Why The Target Moves")
    func testReason() {
        let burned = WeekStoryTarget.whole(2_640)
        #expect(WeekStoryTarget.reason(for: proposal) == "150 less than last week. You burn about \(burned) a day, and your target moves by 150 at most each week.")
        #expect(WeekStoryTarget.macro(165, was: 165.2) == "165 g, no change")
        #expect(WeekStoryTarget.macro(245, was: 275) == "245 g, was 275 g")
    }

    @Test("Test Taking The New Target Finishes The Check-In")
    func testAccepting() async {
        let interactor = makeInteractor()
        interactor.targetProposal = proposal
        let presenter = start(interactor)
        presenter.onChapterPicked(.target)

        presenter.onAcceptTargetPressed()

        #expect(await TestManagers.eventually { interactor.completedWeekStarts == [self.weekStart] })
        #expect(interactor.acceptCount == 1)
        #expect(presenter.isCompleted)
    }

    @Test("Test Keeping The Target Finishes Without Taking It")
    func testKeeping() async {
        let interactor = makeInteractor()
        interactor.targetProposal = proposal
        let presenter = start(interactor)
        presenter.onFinishPressed()

        #expect(await TestManagers.eventually { interactor.completedWeekStarts.count == 1 })
        #expect(interactor.acceptCount == 0)
    }

    @Test("Test Closing Part-Way Leaves The Week To Do")
    func testDismissing() async {
        let interactor = makeInteractor()
        let presenter = start(interactor)
        presenter.onNextPressed()
        presenter.onDismissPressed()
        try? await Task.sleep(for: .milliseconds(50))
        #expect(interactor.completedWeekStarts.isEmpty)
    }

    @Test("Test A Failed Finish Alerts And Stays Open")
    func testAFailedFinish() async {
        let interactor = makeInteractor()
        interactor.completeError = DashboardTestError.failed
        let router = Router()
        let presenter = start(interactor, router: router)
        presenter.onFinishPressed()
        #expect(await TestManagers.eventually { router.alertTitles == ["Unable to Complete Check-In"] })
        #expect(!presenter.isCompleted)
    }

    @Test("Test Looking Back Records Nothing")
    func testPastWeek() async {
        let interactor = makeInteractor()
        let presenter = start(interactor, past: true)
        presenter.onFinishPressed()
        try? await Task.sleep(for: .milliseconds(50))
        #expect(presenter.isCompleted)
        #expect(interactor.completedWeekStarts.isEmpty)
    }

    @Test("Test A Break Can Be Started And Ended")
    func testBreak() async {
        let interactor = makeInteractor()
        let presenter = start(interactor)
        #expect(presenter.offersBreak)
        presenter.onTakeBreakPressed()
        presenter.onStartBreakPressed()
        #expect(await TestManagers.eventually { presenter.breakStage == .started })
        presenter.onEndBreakPressed()
        #expect(await TestManagers.eventually { presenter.breakStage == .none })
        #expect(interactor.breakEvents == ["start", "end"])

        interactor.nutritionStrategySettings.loggingBreakEnabled = false
        #expect(!presenter.offersBreak)
    }

    @Test("Test The Story Shares An Image And Opens The Coach")
    func testSharing() {
        let router = Router()
        let presenter = start(makeInteractor(), router: router)
        presenter.onSharePressed()
        #expect(router.sharedItems.first?.first is UIImage)
        presenter.onAskCoachPressed()
        #expect(router.coachContexts.count == 1)
    }
}

/// The grid of finished weeks.
@MainActor
struct YourWeeksPresenterTests {

    private final class Interactor: SpyGlobalInteractor, YourWeeksInteractor {
        var currentUser: UserModel? = UserModel(userId: "me", weeklySessionGoal: 1)
        var workoutSessions: [WorkoutSessionModel] = []
        var userMeals: [MealLogModel] = []
    }

    private final class Router: YourWeeksRouter {
        let router: AnyRouter = TestRouting.anyRouter
        private(set) var dates: [Date] = []
        func showWeekStoryView(delegate: WeekStoryDelegate) {
            if case .past(let date) = delegate.week { dates.append(date) }
        }
    }

    @Test("Test Only Finished Weeks With Something In Them Are Listed, Newest First")
    func testWeeks() throws {
        let now = DashboardFixture.date(month: 6, day: 17)
        let ago = { (weeks: Int) in Calendar.current.date(byAdding: .weekOfYear, value: -weeks, to: now) ?? now }
        let interactor = Interactor()
        interactor.workoutSessions = [0, 1, 3].map { DashboardFixture.session(id: "\($0)", on: ago($0)) }
        let router = Router()
        let presenter = YourWeeksPresenter(interactor: interactor, router: router, now: { now })

        let weeks = presenter.weeks
        #expect(weeks.count == 2)
        #expect(weeks.allSatisfy { $0.isFull })
        let first = try #require(weeks.first)
        #expect(Calendar.current.isDate(first.start, equalTo: ago(1), toGranularity: .weekOfYear))

        presenter.onWeekPressed(first)
        #expect(router.dates == [first.start])
    }
}
