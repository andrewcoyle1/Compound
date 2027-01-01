//
//  EnergyBalancePresenterTests.swift
//  CompoundUnitTests
//
//  Created by Andrew Coyle on 20/09/2026.
//

import Testing
import Foundation
import SwiftUI
@testable import Compound

/// Eaten against burned: which days count, what the balance is held against, and what it never claims.
///
/// Every day here burns 2,400 kcal, give or take 103.
@MainActor
struct EnergyBalancePresenterTests {

    private final class Interactor: SpyGlobalInteractor, EnergyBalanceInteractor {
        var currentUser: UserModel? = UserModel(userId: "me")
        var draftMeal: MealLogModel?
        var meals: [MealLogModel] = []
        var annotations: [NutritionDayAnnotation] = []
        var foodDays: FoodDays {
            FoodDays(meals: meals, annotations: annotations, calendar: EnergyBalancePresenterTests.calendar) { _ in 2_400 }
        }
        var bodyMeasurements: [BodyMeasurementEntry] = []
        var expenditureHistory: [ExpenditureEstimate] = []
        var isProvisional = false
        var currentExpenditure: ExpenditureEstimate {
            EnergyBalancePresenterTests.estimate(EnergyBalancePresenterTests.now, trendKg: 80, isProvisional: isProvisional)
        }
        var expenditureKcalPerKg: Double = 7_700
        var currentGoal: WeightGoal?
        var currentDietPlan: DietPlan?
        var analyticsSettings = AnalyticsSettings(authorId: "me")
    }

    private final class Router: EnergyBalanceRouter {
        let router: AnyRouter = TestRouting.anyRouter
        private(set) var shown: [String] = []
        private(set) var meals: [MealLogModel] = []
        private(set) var askedAbout: [Date] = []

        func showCoach(context: CoachContext) { shown.append("coach") }
        func showYourPlanView(delegate: YourPlanDelegate) { shown.append(delegate.opensGoal ? "goal" : "plan") }
        func showAddMealView(delegate: AddMealDelegate) { meals.append(delegate.mealLog) }
        func showLogWeightView() { shown.append("logWeight") }
        func showFoodDayView(day: Date) { askedAbout.append(day) }
        func showBalancePlanView(presenter: EnergyBalancePresenter) { shown.append("besidePlan") }
        func showBalanceScaleView(presenter: EnergyBalancePresenter) { shown.append("scale") }
        func dismissLastScreen() { shown.append("back") }
    }

    private static let calendar = Calendar.current
    /// A Wednesday, at noon.
    private static let now = TrainingTabFixture.date(month: 12, day: 30, hour: 12)

    private static func estimate(_ day: Date, trendKg: Double, isProvisional: Bool = false) -> ExpenditureEstimate {
        ExpenditureEstimate(
            day: day, kcal: 2_400, source: isProvisional ? .prior : .adaptive, isProvisional: isProvisional, trendWeightKg: trendKg,
            weeklyTrendChangeKg: 0, loggedDays: 28, weighInCount: 28, windowDays: 28, stepAdjustmentKcal: 0, sdKcal: 80
        )
    }

    /// The day `ago` days back, at midnight.
    private func day(_ ago: Int) -> Date {
        let today = Self.calendar.startOfDay(for: Self.now)
        return Self.calendar.date(byAdding: .day, value: -ago, to: today) ?? today
    }

    private func meal(_ ago: Int, _ kcal: Double) -> MealLogModel {
        let item = MealItemModel(
            itemId: UUID().uuidString, sourceType: .ingredient, sourceId: "food", displayName: "Food",
            amount: 1, unit: "serving", nutrients: [.calories: kcal]
        )
        return MealLogModel(mealId: UUID().uuidString, authorId: "me", dayKey: day(ago).dayKey, date: day(ago), items: [item])
    }

    private func plan(_ kcal: Double) -> DietPlan {
        DietPlan(
            planId: "plan", userId: "me", createdAt: day(200), tdeeEstimate: 2_400, preferredDiet: PreferredDiet.balanced.rawValue,
            calorieFloor: CalorieFloor.standard.rawValue, trainingType: "moderate", calorieDistribution: CalorieDistribution.even.rawValue,
            proteinIntake: ProteinIntake.moderate.rawValue,
            days: Array(repeating: DailyMacroTarget(calories: kcal, proteinGrams: 150, carbGrams: 200, fatGrams: 60), count: 7)
        )
    }

    private func goal(_ objective: OverarchingObjective, begun ago: Int = 100) -> WeightGoal {
        WeightGoal(
            userId: "me", objective: objective, startingWeightKg: 82, targetWeightKg: objective == .loseWeight ? 75 : 90,
            weeklyChangeKg: 0.4, createdAt: day(ago)
        )
    }

    private let interactor = Interactor()
    private let router = Router()

    /// `kcal` by days ago.
    private func makePresenter(_ kcal: [Int: Double]) -> EnergyBalancePresenter {
        interactor.meals = kcal.map { meal($0.key, $0.value) }
        return EnergyBalancePresenter(interactor: interactor, router: router, now: Self.now, calendar: Self.calendar)
    }

    private func every(_ days: ClosedRange<Int>, _ kcal: Double) -> [Int: Double] {
        Dictionary(uniqueKeysWithValues: days.map { ($0, kcal) })
    }

    // MARK: - Which days count

    /// Breakfast is not a day of eating, nor is one coffee, nor is a day with nothing logged.
    @Test("Test Today, Half Logged And Empty Days Are Left Out")
    func testTodayHalfLoggedAndEmptyDaysAreLeftOut() throws {
        let presenter = makePresenter([0: 500, 1: 2_000, 2: 2_000, 3: 2_000, 4: 2_000, 5: 180])

        let whole = try #require(presenter.whole)
        #expect(whole.counted == 4)
        #expect(whole.gap == -400)
        #expect(presenter.isTodayWaiting)
        #expect(presenter.unit(whole) == "kcal under a day")
        #expect(presenter.caption(whole) == "From 4 days. Today isn't over yet")
    }

    @Test("Test Three Full Days Are Too Few For An Average")
    func testThreeFullDaysAreTooFewForAnAverage() {
        let presenter = makePresenter(every(1...3, 2_000))

        #expect(presenter.whole == nil)
        #expect(presenter.fullDays == 3)
        // Any one of them can still be read.
        #expect(presenter.stretch(ofBar: [day(1)])?.gap == -400)
    }

    @Test("Test A Fast They Said Was One Counts")
    func testAFastTheySaidWasOneCounts() {
        interactor.annotations = [NutritionDayAnnotation(dayKey: day(4).dayKey, authorId: "me", isFastingDay: true)]
        let presenter = makePresenter(every(1...3, 2_400))

        #expect(presenter.whole?.counted == 4)
        #expect(presenter.whole?.gap == -600)
    }

    // MARK: - Tapping

    @Test("Test Tapping A Day Shows That Day And Tapping Again Lets Go")
    func testTappingADayShowsThatDayAndTappingAgainLetsGo() throws {
        let presenter = makePresenter(every(2...7, 2_000).merging([1: 3_000]) { $1 })

        presenter.onBarPressed(day(1))
        #expect(presenter.isOneDay)
        #expect(presenter.shown?.gap == 600)
        #expect(presenter.unit(try #require(presenter.shown)) == "kcal over")

        presenter.onBarPressed(day(1))
        #expect(presenter.shown == presenter.whole)
    }

    @Test("Test A Half Logged Day Asks Whether It Was Everything")
    func testAHalfLoggedDayAsksWhetherItWasEverything() {
        let presenter = makePresenter([1: 180, 2: 2_000])

        presenter.onBarPressed(day(2))
        presenter.onAskPressed()
        #expect(router.askedAbout.isEmpty)

        presenter.onBarPressed(day(1))
        #expect(presenter.shown == nil)
        #expect(presenter.missingText.hasSuffix("looks half logged, so it's left out"))
        presenter.onAskPressed()
        #expect(router.askedAbout == [day(1)])
    }

    @Test("Test A Week Opens On Its Own Days")
    func testAWeekOpensOnItsOwnDays() {
        let presenter = makePresenter(every(1...49, 2_000))
        presenter.onSpanPicked(.weeks)
        #expect(presenter.bars.count == 7)

        presenter.onBarPressed(day(49))
        presenter.onItsDaysPressed()

        #expect(presenter.span == .days)
        #expect(presenter.days.first == day(49))
        #expect(!presenter.isTodayWaiting)
        presenter.onThisWeekPressed()
        #expect(presenter.days.first == day(7))
    }

    // MARK: - What it means

    /// Inside what the burn may be off by, it is about even, and nothing is said about weight.
    @Test("Test A Gap Smaller Than The Estimate's Own Error Is About Even")
    func testAGapSmallerThanTheEstimatesOwnErrorIsAboutEven() throws {
        let presenter = makePresenter(every(1...7, 2_320))

        #expect(presenter.giveOrTake == 102)
        #expect(presenter.isAboutEven(try #require(presenter.whole)))
        #expect(presenter.weightNote == nil)
        #expect(presenter.evenNote?.title == "Give or take 102")
    }

    @Test("Test The Weight It Comes To Hides With The Weight")
    func testTheWeightItComesToHidesWithTheWeight() throws {
        let presenter = makePresenter(every(1...7, 1_850))
        #expect(abs(try #require(presenter.weeklyKg) + 0.5) < 0.001)

        interactor.analyticsSettings.isWeightHidden = true
        #expect(presenter.weeklyKg == nil)
        #expect(presenter.weightNote == nil)
    }

    @Test("Test Over Is Never A Warning To Somebody Gaining")
    func testOverIsNeverAWarningToSomebodyGaining() {
        interactor.currentGoal = goal(.gainWeight)
        #expect(makePresenter(every(1...7, 2_800)).goalNote?.title == "Over is the plan")
        interactor.currentGoal = nil
        #expect(makePresenter(every(1...7, 2_800)).goalNote?.title == "Just so you know")
    }

    @Test("Test One Day Can Keep A Week Off Its Plan")
    func testOneDayCanKeepAWeekOffItsPlan() {
        interactor.currentGoal = goal(.loseWeight)
        interactor.currentDietPlan = plan(2_000)
        let onPlan = makePresenter(every(1...7, 2_000))
        #expect(onPlan.isOnPlan)
        #expect(onPlan.tippingDay == nil)
        #expect(!onPlan.showsAgainstPlan)

        let tipped = makePresenter(every(1...6, 2_000).merging([7: 3_800]) { $1 })
        #expect(!tipped.isOnPlan)
        #expect(tipped.tippingDay == day(7))
        #expect(tipped.showsAgainstPlan)
        #expect(tipped.againstPlanTitle == "Less than you planned")
    }

    @Test("Test A New Goal Splits The Weeks Around It")
    func testANewGoalSplitsTheWeeksAroundIt() {
        interactor.currentGoal = goal(.loseWeight, begun: 14)
        let presenter = makePresenter(every(1...14, 1_900).merging(every(15...49, 2_600)) { $1 })
        presenter.onSpanPicked(.weeks)

        #expect(presenter.whole?.gap == -500)
        #expect(presenter.subtitle == "since your new goal")
        #expect(presenter.split?.before.count == 35)
    }

    // MARK: - When the scale disagrees

    private func history(from first: Double, to last: Double) -> [ExpenditureEstimate] {
        (1...28).reversed().map { ago in Self.estimate(day(ago), trendKg: first + (last - first) * Double(28 - ago) / 27) }
    }

    /// 700 under a day for four weeks is about 2.5 kg.
    @Test("Test Weight That Held Against A Large Gap Is Said")
    func testWeightThatHeldAgainstALargeGapIsSaid() {
        interactor.expenditureHistory = history(from: 80, to: 80)
        let held = makePresenter(every(1...28, 1_700))
        #expect(held.disagreement?.isOpposite == false)
        #expect(held.disagreementDetail == "700 under a day, but your weight held.")

        interactor.expenditureHistory = history(from: 80, to: 83)
        #expect(makePresenter(every(1...28, 1_700)).disagreementDetail == "700 under a day, but your weight went up.")
    }

    @Test("Test Weight That Followed The Gap Is Not Mentioned")
    func testWeightThatFollowedTheGapIsNotMentioned() {
        interactor.expenditureHistory = history(from: 80, to: 77.5)
        #expect(makePresenter(every(1...28, 1_700)).disagreement == nil)
        // Too few full days to say either way.
        interactor.expenditureHistory = history(from: 80, to: 80)
        #expect(makePresenter(every(1...20, 1_700)).disagreement == nil)
    }

    // MARK: - Actions

    /// Until the burn is measured, a weigh-in helps most, unless today's is in.
    @Test("Test While Learning The Button Weighs In")
    func testWhileLearningTheButtonWeighsIn() {
        interactor.isProvisional = true
        let presenter = makePresenter(every(1...5, 2_000))
        #expect(presenter.actionTitle == "Weigh In")
        #expect(presenter.disagreement == nil)
        presenter.onActionPressed()
        #expect(router.shown == ["logWeight"])

        interactor.bodyMeasurements = [BodyMeasurementEntry(id: "w", authorId: "me", weightKg: 80, date: Self.now)]
        #expect(presenter.actionTitle == "Log Food")
        presenter.onActionPressed()
        #expect(router.meals.count == 1)
    }

    @Test("Test The Pages Behind It Close To The Balance, Not To Progress")
    func testItsPagesCloseToTheBalance() {
        let presenter = makePresenter([:])
        presenter.onAgainstPlanPressed()
        presenter.onDonePressed()
        presenter.onDisagreementPressed()
        presenter.onWeeksPressed()
        #expect(router.shown == ["besidePlan", "back", "scale", "back"])
    }

    /// A meal already begun is opened, not thrown away.
    @Test("Test Adding A Meal Opens The One Already Begun")
    func testAddingAMealOpensTheOneAlreadyBegun() {
        let presenter = makePresenter([:])
        let draft = meal(0, 300)
        interactor.draftMeal = draft

        presenter.onAddMealPressed()

        #expect(router.meals.map(\.mealId) == [draft.mealId])
    }
}
