//
//  YourPlanPresenterTests.swift
//  CompoundUnitTests
//

import Testing
import Foundation
@testable import Compound

/// Your Plan: what changes, when it begins, and what Undo puts back.
@MainActor
struct YourPlanPresenterTests {

    // MARK: - Doubles

    private final class Interactor: SpyGlobalInteractor, YourPlanInteractor {
        var currentUser: UserModel?
        var currentGoal: WeightGoal?
        var currentDietPlan: DietPlan?
        var currentWeightKilograms: Double? = 80
        var planningExpenditureKcal: Double = 2_600
        var targetProposal: TargetProposal?
        var analyticsSettings = AnalyticsSettings(authorId: "user-1")
        var activeMesocycle: Mesocycle?
        var foodLogSettings = FoodLogSettings(authorId: "user-1")
        func saveFoodLogSettings(_ settings: FoodLogSettings) async throws { foodLogSettings = settings }
        var currentExpenditure = ExpenditureEstimate(
            day: YourPlanPresenterTests.now, kcal: 2_600, source: .adaptive, isProvisional: false, trendWeightKg: 80,
            weeklyTrendChangeKg: -0.4, loggedDays: 26, weighInCount: 20, windowDays: 28, stepAdjustmentKcal: 0
        )

        private let nutrition = TestManagers.nutritionManager()
        var saveError: Error?
        private(set) var savedPlans: [DietPlan] = []
        private(set) var savedGoals: [WeightGoal] = []
        private(set) var editedGoals: [WeightGoal] = []
        private(set) var currentGoalIds: [String?] = []
        private(set) var abandonedCount = 0
        private(set) var dismissedCount = 0
        private(set) var savedWeights: [Double?] = []

        func computeDietPlan(delegate: DietPlanDelegate, goal: WeightGoal?, expenditureKcal: Double, targetKcal: Double?) -> DietPlan {
            nutrition.computeDietPlan(
                user: currentUser, delegate: delegate, mesocycle: activeMesocycle, expenditureKcal: expenditureKcal, targetKcal: targetKcal, goal: goal
            )
        }

        func saveWholeDietPlan(_ plan: DietPlan) async throws {
            if let saveError { throw saveError }
            savedPlans.append(plan)
        }

        func dismissTargetProposal() { dismissedCount += 1 }
        func clearDismissedTargetProposal() { }

        var isCurrentGoalReached = false
        private(set) var lastGoalEndings: [WeightGoal.GoalStatus] = []
        func saveGoal(_ goal: WeightGoal, endingLastAs status: WeightGoal.GoalStatus) async throws {
            savedGoals.append(goal)
            lastGoalEndings.append(status)
        }

        @discardableResult
        func updateGoal(objective: OverarchingObjective, targetWeightKg: Double, weeklyChangeKg: Double) async throws -> WeightGoal {
            let edited = WeightGoal(
                userId: "user-1", objective: objective, startingWeightKg: currentGoal?.startingWeightKg ?? 0,
                targetWeightKg: targetWeightKg, weeklyChangeKg: weeklyChangeKg, id: currentGoal?.id
            )
            editedGoals.append(edited)
            return edited
        }

        func updateCurrentGoalId(goalId: String?) async throws { currentGoalIds.append(goalId) }
        func abandonGoal() async throws { abandonedCount += 1 }
        func saveBodyMeasurement(bodyMeasurement: BodyMeasurementEntry) async throws { savedWeights.append(bodyMeasurement.weightKg) }
        func updateWeight(userId: String, weight: Double, weightUnitPreference: WeightUnitPreference) async throws { }
    }

    private final class Router: YourPlanRouter {
        let router: AnyRouter = TestRouting.anyRouter
        private(set) var parts: [YourPlanPart] = []
        private(set) var alerts: [String] = []
        func showYourPlanPart(_ part: YourPlanPart, presenter: YourPlanPresenter) { parts.append(part) }
        func showLogWeightView() { }
        func showAlert(title: String, error: Error) { alerts.append(title) }
    }

    private struct Screen {
        let presenter: YourPlanPresenter
        let interactor: Interactor
        let router: Router
    }

    // MARK: - Fixtures

    /// Wednesday 14 October 2026, at noon.
    private nonisolated static let now = Calendar.current.date(from: DateComponents(year: 2026, month: 10, day: 14, hour: 12)) ?? Date()
    private let today = "2026-10-14"
    private let tomorrow = "2026-10-15"

    private func goal(_ objective: OverarchingObjective = .loseWeight, from: Double = 84, to target: Double = 76, rate: Double = 0.4) -> WeightGoal {
        WeightGoal(
            userId: "user-1", objective: objective, startingWeightKg: from, targetWeightKg: target, weeklyChangeKg: rate,
            createdAt: Self.now.addingTimeInterval(-40 * 86_400), id: "goal-1"
        )
    }

    private func plan(_ kcal: Double = 2_160, startsOn: String? = nil) -> DietPlan {
        var plan = DietPlan(
            planId: "plan-1", userId: "user-1", createdAt: Self.now, tdeeEstimate: 2_600,
            preferredDiet: PreferredDiet.balanced.rawValue, calorieFloor: CalorieFloor.standard.rawValue, trainingType: "moderate",
            calorieDistribution: CalorieDistribution.even.rawValue, proteinIntake: ProteinIntake.moderate.rawValue,
            days: Array(repeating: DailyMacroTarget(calories: kcal, proteinGrams: 160, carbGrams: 220, fatGrams: 70), count: 7)
        )
        plan.startsOn = startsOn
        return plan
    }

    private func makeScreen(
        goal: WeightGoal?,
        plan: DietPlan?,
        opensGoal: Bool = false,
        needsGoal: Bool = false,
        opensSplit: Bool = false,
        _ set: (Interactor) -> Void = { _ in }
    ) -> Screen {
        let interactor = Interactor()
        interactor.currentUser = UserModel(
            userId: "user-1", submittedGender: .male, submittedHeightCentimeters: 180, submittedWeightUnitPreference: .kilograms
        )
        interactor.currentGoal = goal
        interactor.currentDietPlan = plan
        set(interactor)
        let router = Router()
        let presenter = YourPlanPresenter(
            interactor: interactor, router: router, delegate: YourPlanDelegate(opensGoal: opensGoal, needsGoal: needsGoal, opensSplit: opensSplit), now: { Self.now }
        )
        return Screen(presenter: presenter, interactor: interactor, router: router)
    }

    // MARK: - What it opens on

    @Test("Test A Saved Plan Is The Sum It Was Made From")
    func testSavedPlan() throws {
        let screen = makeScreen(goal: goal(), plan: plan())
        let sum = try #require(screen.presenter.sum)
        #expect(screen.presenter.stage == .plan)
        #expect(sum.burnKcal == 2_600)
        #expect(sum.eatKcal == 2_160)
        #expect(sum.lessKcal == 440)
        #expect(!screen.presenter.isChanged)
    }

    @Test("Test Without A Weight There Is Nothing To Work Out")
    func testNoWeight() async {
        let screen = makeScreen(goal: nil, plan: nil) { $0.currentWeightKilograms = nil }
        #expect(screen.presenter.stage == .noWeight)
        #expect(screen.presenter.sum == nil)

        screen.presenter.firstWeight = 82
        await screen.presenter.onFirstWeightPressed()

        #expect(screen.interactor.savedWeights == [82])
        #expect(screen.presenter.stage == .first)
        #expect(screen.presenter.weightKg == 82)
    }

    @Test("Test The Way In From The Goal Opens On The Goal Once")
    func testOpensOnTheGoal() {
        let screen = makeScreen(goal: goal(), plan: plan(), opensGoal: true)
        screen.presenter.onViewAppear()
        screen.presenter.onViewAppear()
        #expect(screen.router.parts == [.goal])
    }

    @Test("Test Setting Up Food Opens On Protein, Carbs And Fat")
    func testOpensOnTheSplit() {
        let screen = makeScreen(goal: nil, plan: nil, opensSplit: true)
        screen.presenter.onViewAppear()
        #expect(screen.router.parts == [.split])
    }

    @Test("Test A First Goal To Hold Is Saved As One")
    func testFirstGoalToHold() async {
        let screen = makeScreen(goal: nil, plan: nil, opensGoal: true, needsGoal: true)
        screen.presenter.onViewAppear()
        await screen.presenter.onSavePressed()
        #expect(screen.interactor.savedGoals.map(\.objective) == [.maintain])
        #expect(!screen.presenter.isChanged)
    }

    // MARK: - Saving

    @Test("Test The First Plan Begins Today")
    func testFirstPlan() async {
        let screen = makeScreen(goal: nil, plan: nil)
        #expect(screen.presenter.stage == .first)

        await screen.presenter.onSavePressed()

        #expect(screen.interactor.savedPlans.map(\.startsOn) == [today])
        #expect(screen.interactor.savedGoals.isEmpty)
        #expect(screen.presenter.stage == .saved)
        #expect(screen.presenter.saved?.startsToday == true)
    }

    @Test("Test A Slower Pace Edits The Goal And Begins Tomorrow")
    func testSlowerPace() async throws {
        let screen = makeScreen(goal: goal(), plan: plan())
        screen.presenter.rate = 0.25
        #expect(screen.presenter.stage == .changed)
        let eats = try #require(screen.presenter.sum?.eatKcal)
        #expect(eats > 2_160)
        #expect(screen.interactor.savedPlans.isEmpty)

        await screen.presenter.onSavePressed()

        #expect(screen.interactor.editedGoals.map(\.weeklyChangeKg) == [0.25])
        #expect(screen.interactor.savedGoals.isEmpty)
        let saved = try #require(screen.interactor.savedPlans.last)
        #expect(saved.startsOn == tomorrow)
        #expect(saved.days(on: today).first?.calories == 2_160)
        #expect(saved.days(on: tomorrow).first.map { Int($0.calories.rounded()) } == eats)
        #expect(screen.presenter.eatBeforeKcal == 2_160)
    }

    @Test("Test Start Today Moves The Beginning And Keeps Yesterday")
    func testStartToday() async throws {
        let screen = makeScreen(goal: goal(), plan: plan())
        screen.presenter.rate = 0.25
        await screen.presenter.onSavePressed()
        await screen.presenter.onStartTodayPressed()

        let saved = try #require(screen.interactor.savedPlans.last)
        #expect(saved.startsOn == today)
        #expect(saved.days(on: "2026-10-13").first?.calories == 2_160)
        #expect(screen.presenter.saved?.startsToday == true)
        // Once is enough.
        await screen.presenter.onStartTodayPressed()
        #expect(screen.interactor.savedPlans.count == 2)
    }

    @Test("Test Undo Puts The Plan And The Goal Back")
    func testUndoAfterSaving() async {
        let before = plan(startsOn: "2026-09-01")
        let screen = makeScreen(goal: goal(), plan: before)
        screen.presenter.rate = 0.25
        await screen.presenter.onSavePressed()
        await screen.presenter.onUndoPressed()

        #expect(screen.interactor.savedPlans.last == before)
        #expect(screen.interactor.editedGoals.map(\.weeklyChangeKg) == [0.25, 0.4])
        #expect(screen.presenter.stage == .plan)
        #expect(screen.presenter.sum?.eatKcal == 2_160)
    }

    @Test("Test Undo Before Saving Writes Nothing")
    func testUndoBeforeSaving() async {
        let screen = makeScreen(goal: goal(), plan: plan())
        screen.presenter.objective = .maintain
        await screen.presenter.onUndoPressed()
        #expect(screen.presenter.stage == .plan)
        #expect(screen.interactor.savedPlans.isEmpty)
        #expect(screen.interactor.editedGoals.isEmpty)
    }

    @Test("Test Turning Round Is A New Goal From Today's Weight")
    func testTurningRound() async throws {
        let screen = makeScreen(goal: goal(), plan: plan())
        screen.presenter.objective = .gainWeight
        await screen.presenter.onSavePressed()

        let new = try #require(screen.interactor.savedGoals.first)
        #expect(new.id != "goal-1")
        #expect(new.startingWeightKg == 80)
        #expect(new.targetWeightKg > 80)
        #expect(screen.interactor.currentGoalIds == [new.id])
        #expect(screen.interactor.savedPlans.last?.days.average.map { $0.calories > 2_600 } == true)
    }

    @Test("Test A Goal That Was Reached Is Put Away As Completed, And Any Other As Abandoned")
    func testHowTheLastGoalEnds() async {
        for isReached in [true, false] {
            let screen = makeScreen(goal: goal(), plan: plan()) { $0.isCurrentGoalReached = isReached }
            // Holding ends a goal only once it was reached. Turning round always does.
            screen.presenter.objective = isReached ? .maintain : .gainWeight
            await screen.presenter.onSavePressed()
            #expect(screen.interactor.lastGoalEndings == [isReached ? .completed : .abandoned])
        }
    }

    @Test("Test A Save That Fails Says So And Keeps The Changes")
    func testFailedSave() async {
        let screen = makeScreen(goal: goal(), plan: plan()) { $0.saveError = URLError(.cannotWriteToFile) }
        screen.presenter.onProteinPicked(.high)
        await screen.presenter.onSavePressed()
        #expect(screen.router.alerts.count == 1)
        #expect(screen.presenter.stage == .changed)
        #expect(screen.presenter.saved == nil)
    }

    // MARK: - What moves the calories

    /// The estimate has moved since the plan was made, and that waits for the goal or a suggestion.
    @Test("Test Another Split Or Week Keeps The Calories")
    func testSplitKeepsTheCalories() throws {
        let screen = makeScreen(goal: goal(), plan: plan()) { $0.planningExpenditureKcal = 2_800 }
        screen.presenter.onProteinPicked(.high)
        #expect(screen.presenter.sum?.eatKcal == 2_160)
        #expect(screen.presenter.draftGoal?.id == "goal-1")

        screen.presenter.distribution = .varied
        let days = try #require(screen.presenter.drafted?.days)
        #expect(Set(days.map { Int($0.calories.rounded()) }).count == 2)
        #expect(abs((days.average?.calories ?? 0) - 2_160) < 1)
    }

    @Test("Test The Picked Days Are The High Ones")
    func testPickedDays() throws {
        let screen = makeScreen(goal: goal(), plan: plan())
        screen.presenter.distribution = .varied
        #expect(screen.presenter.highDays == [0, 2, 4])
        screen.presenter.onDayPressed(0)
        screen.presenter.onDayPressed(5)
        #expect(screen.presenter.highDays == [2, 4, 5])

        let days = try #require(screen.presenter.drafted?.days.map(\.calories))
        let highest = try #require(days.max())
        #expect(days.indices.filter { days[$0] == highest } == [2, 4, 5])
    }

    @Test("Test One Day Always Has More And One Less")
    func testDaysCannotAllBeHigh() {
        let screen = makeScreen(goal: goal(), plan: plan())
        screen.presenter.distribution = .varied
        for day in [0, 2] { screen.presenter.onDayPressed(day) }
        #expect(screen.presenter.highDays == [4])
        screen.presenter.onDayPressed(4)
        #expect(screen.presenter.highDays == [4])
        for day in [0, 1, 2, 3, 5] { screen.presenter.onDayPressed(day) }
        screen.presenter.onDayPressed(6)
        #expect(screen.presenter.highDays.count == 6)
    }

    // MARK: - The limits

    @Test("Test A Pace Past A Quarter Of What You Burn Is Held There")
    func testTheQuarter() throws {
        let screen = makeScreen(goal: goal(), plan: plan())
        screen.presenter.rate = 0.8
        #expect(screen.presenter.limit == .quarter)
        #expect(screen.presenter.draftSum?.eatKcal == 1_950)
        // 650 × 7 ÷ 7,700
        let possible = try #require(screen.presenter.limitedRateKg)
        #expect(abs(possible - 0.59) < 0.01)

        screen.presenter.onMakePossiblePressed()
        #expect(screen.presenter.limit == nil)
        #expect(abs(screen.presenter.rate - 0.55) < 0.001)
    }

    @Test("Test Losing Opens On A Pace The Calories Can Keep")
    func testLosingOpensWithoutAWarning() {
        // The usual pace at 80 kg is 0.6 kg a week, 660 kcal a day, which is past a quarter of 2,200.
        let screen = makeScreen(goal: nil, plan: nil) { $0.planningExpenditureKcal = 2_200 }
        screen.presenter.objective = .gainWeight
        screen.presenter.objective = .loseWeight
        #expect(screen.presenter.limit == nil)
        #expect(screen.presenter.rate > 0)
    }

    @Test("Test The Floor Holds Before The Quarter Does")
    func testTheFloor() {
        let screen = makeScreen(goal: goal(), plan: plan()) { $0.planningExpenditureKcal = 1_800 }
        screen.presenter.rate = 0.5
        #expect(screen.presenter.limit == .floor(kcal: 1_500))
        #expect(screen.presenter.draftSum?.eatKcal == 1_500)
    }

    // MARK: - The suggestion

    private func suggestion(_ kcal: Double) -> TargetProposal {
        TargetProposal(
            expenditureKcal: 2_750, currentTargetKcal: 2_160, proposedTargetKcal: kcal, weeklyTrendChangeKg: -0.6,
            goalWeeklyChangeKg: -0.4, reason: .expenditureMoved
        )
    }

    @Test("Test A Suggested Target Is Taken From Tomorrow And Leaves The Goal")
    func testTakingTheSuggestion() async throws {
        let screen = makeScreen(goal: goal(), plan: plan()) { $0.targetProposal = self.suggestion(2_300) }
        #expect(screen.presenter.stage == .proposal)
        #expect(screen.presenter.sum?.eatKcal == 2_300)
        #expect(screen.presenter.eatBeforeKcal == 2_160)

        await screen.presenter.onProposalAccepted()

        let saved = try #require(screen.interactor.savedPlans.last)
        #expect(saved.startsOn == tomorrow)
        #expect(saved.tdeeEstimate == 2_750)
        #expect(saved.days.average.map { Int($0.calories.rounded()) } == 2_300)
        #expect(screen.interactor.editedGoals.isEmpty && screen.interactor.savedGoals.isEmpty)
    }

    @Test("Test Keeping The Target Dismisses The Suggestion")
    func testKeepingTheTarget() {
        let screen = makeScreen(goal: goal(), plan: plan()) { $0.targetProposal = self.suggestion(2_300) }
        screen.presenter.onProposalKept()
        #expect(screen.interactor.dismissedCount == 1)
        #expect(screen.presenter.stage == .plan)
        #expect(screen.interactor.savedPlans.isEmpty)
    }

    // MARK: - A hidden weight

    @Test("Test A Hidden Weight Is In None Of The Words")
    func testHiddenWeight() throws {
        let screen = makeScreen(goal: goal(), plan: plan()) { interactor in
            interactor.analyticsSettings.isWeightHidden = true
            interactor.targetProposal = self.suggestion(2_300)
        }
        let presenter = screen.presenter
        #expect(!presenter.proposalDetail.contains("76"))
        presenter.onProposalKept()
        presenter.rate = 0.8
        let sum = try #require(presenter.sum)
        let limit = try #require(presenter.limit)
        for words in [presenter.subtitle, presenter.lessDetail(sum), presenter.changeWords, presenter.limitDetail(limit)] {
            #expect(!words.contains("kg"))
        }
    }

    // MARK: - By a day, and a long way

    @Test("Test Picking The Day Sets The Pace")
    func testByADay() {
        let screen = makeScreen(goal: goal(to: 76), plan: plan())
        screen.presenter.isByDate = true

        screen.presenter.weeksAway = 10

        #expect(abs(screen.presenter.draft.rateKg - 0.4) < 0.001)
        #expect(screen.presenter.weeksAway == 10)
        // Another weight keeps the day.
        screen.presenter.target = 77
        #expect(screen.presenter.weeksAway == 10)
        #expect(abs(screen.presenter.draft.rateKg - 0.3) < 0.001)
        // Sooner than is sensible is the soonest.
        screen.presenter.weeksAway = 1
        #expect(screen.presenter.draft.rateKg <= 0.81)
    }

    @Test("Test A Long Way Has A First Stop")
    func testFirstStop() {
        let screen = makeScreen(goal: goal(to: 76), plan: plan())
        #expect(screen.presenter.firstStopKg == nil)
        screen.presenter.target = 65
        #expect(screen.presenter.firstStopKg == 76)
        screen.presenter.onFirstStopPressed()
        #expect(screen.presenter.target == 76)
        #expect(screen.presenter.firstStopKg == nil)
    }

    // MARK: - For a while

    @Test("Test A Break Starts Tomorrow At What You Burn, And Ends By Itself")
    func testBreak() async throws {
        let screen = makeScreen(goal: goal(), plan: plan())

        await screen.presenter.onTakeBreakPressed()

        let saved = try #require(screen.interactor.savedPlans.last)
        #expect(saved.days(on: today).first?.calories == 2_160)
        #expect(saved.days(on: tomorrow).first?.calories == 2_600)
        #expect(saved.days(on: "2026-10-28").first?.calories == 2_600)
        #expect(saved.days(on: "2026-10-29").first?.calories == 2_160)
        #expect(!screen.presenter.canTakeBreak)

        await screen.presenter.onEndSpellPressed()
        #expect(screen.interactor.savedPlans.last?.spells == nil)
    }

    @Test("Test A Break Under Way Is What The Page Leads With")
    func testBreakUnderWay() {
        var onBreak = plan()
        let days = onBreak.days.map { $0.moved(to: 2_600) }
        onBreak.spells = [DietPlan.Spell(kind: DietPlan.SpellKind.rest.rawValue, startsOn: "2026-10-12", endsOn: "2026-10-18", days: days)]
        #expect(makeScreen(goal: goal(), plan: onBreak).presenter.breakDay?.calories == 2_600)

        // One that starts tomorrow doesn't lead yet.
        onBreak.spells = [DietPlan.Spell(kind: DietPlan.SpellKind.rest.rawValue, startsOn: tomorrow, endsOn: "2026-10-28", days: days)]
        let before = makeScreen(goal: goal(), plan: onBreak).presenter
        #expect(before.breakDay == nil)
        #expect(before.spellTitle == "A break from tomorrow: eat \(2_600.formatted())")
    }

    @Test("Test A Bigger Day Leaves The Seven Days Adding Up To The Same")
    func testBiggerDay() async throws {
        let screen = makeScreen(goal: goal(), plan: plan())
        // Saturday 17 October.
        screen.presenter.onBiggerDayPicked(2)
        screen.presenter.biggerValue = 2_760

        await screen.presenter.onSaveBiggerDayPressed()

        let saved = try #require(screen.interactor.savedPlans.last)
        let week = saved.days(on: tomorrow).map(\.calories)
        #expect(week[5] == 2_760)
        #expect(abs(week[0] - 2_060) < 0.01)
        #expect(abs(week.reduce(0, +) - 7 * 2_160) < 0.01)
        #expect(saved.days(on: "2026-10-22").first?.calories == 2_160)
    }

    @Test("Test Your Own Numbers Outlast Another Goal")
    func testOwnNumbers() async throws {
        let screen = makeScreen(goal: goal(), plan: plan())
        screen.presenter.onOwnOpened()
        screen.presenter.own = OwnNumbers(protein: 180, carbs: 200, fat: 60)

        await screen.presenter.onUseOwnPressed()

        let saved = try #require(screen.interactor.savedPlans.last)
        #expect(saved.isOwn == true)
        #expect(saved.days.first?.calories == 2_060)
        #expect(saved.startsOn == tomorrow)
        screen.presenter.onPacePicked(.gentle)
        #expect(screen.presenter.draftSum?.eatKcal == 2_060)
    }

    @Test("Test Your Own Numbers Can't Go Under The Floor")
    func testOwnTooLow() async {
        let screen = makeScreen(goal: goal(), plan: plan())
        screen.presenter.own = OwnNumbers(protein: 100, carbs: 50, fat: 30)
        await screen.presenter.onUseOwnPressed()
        #expect(screen.presenter.isOwnTooLow)
        #expect(screen.interactor.savedPlans.isEmpty)
    }

    @Test("Test Calories Only Hides The Rest Everywhere, And Brings It Back")
    func testCaloriesOnly() async {
        let screen = makeScreen(goal: goal(), plan: plan())
        await screen.presenter.onCaloriesOnlyPressed()
        #expect(screen.presenter.isCaloriesOnly)
        #expect(!screen.interactor.foodLogSettings.showProteinRing)
        await screen.presenter.onCaloriesOnlyPressed()
        #expect(screen.interactor.foodLogSettings.showMacrosInLogger)
    }
}
