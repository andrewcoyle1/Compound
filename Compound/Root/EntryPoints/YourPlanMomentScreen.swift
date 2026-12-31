//
//  YourPlanMomentScreen.swift
//  Compound
//
//  Your Plan as it is for one person at one moment, for screenshots and previews: the same screens on
//  a plan made up here.
//

import SwiftUI

/// Named by the launch argument that opens it, which `scripts/screenshots.sh` finds here.
enum YourPlanMoment: String, CaseIterable {
    case plan = "STARTSCREEN_YOUR_PLAN"
    case first = "STARTSCREEN_YOUR_PLAN_FIRST"
    case noWeight = "STARTSCREEN_YOUR_PLAN_NO_WEIGHT"
    case learning = "STARTSCREEN_YOUR_PLAN_LEARNING"
    case proposal = "STARTSCREEN_YOUR_PLAN_PROPOSAL"
    case changed = "STARTSCREEN_YOUR_PLAN_CHANGED"
    case saved = "STARTSCREEN_YOUR_PLAN_SAVED"
    case hidden = "STARTSCREEN_YOUR_PLAN_HIDDEN"
    case goal = "STARTSCREEN_YOUR_PLAN_GOAL"
    case limit = "STARTSCREEN_YOUR_PLAN_LIMIT"
    case gain = "STARTSCREEN_YOUR_PLAN_GAIN"
    case stay = "STARTSCREEN_YOUR_PLAN_STAY"
    case hiddenGoal = "STARTSCREEN_YOUR_PLAN_HIDDEN_GOAL"
    case split = "STARTSCREEN_YOUR_PLAN_SPLIT"
    case days = "STARTSCREEN_YOUR_PLAN_DAYS"
    case byDate = "STARTSCREEN_YOUR_PLAN_BY_DATE"
    case longWay = "STARTSCREEN_YOUR_PLAN_LONG_WAY"
    case rest = "STARTSCREEN_YOUR_PLAN_BREAK"
    case onBreak = "STARTSCREEN_YOUR_PLAN_ON_BREAK"
    case bigger = "STARTSCREEN_YOUR_PLAN_BIGGER_DAY"
    case own = "STARTSCREEN_YOUR_PLAN_OWN"
    case caloriesOnly = "STARTSCREEN_YOUR_PLAN_CALORIES_ONLY"
    case reached = "STARTSCREEN_GOAL_REACHED"
    case reachedLower = "STARTSCREEN_GOAL_REACHED_LOWER"
    case reachedSet = "STARTSCREEN_GOAL_REACHED_SET"
    case reachedHidden = "STARTSCREEN_GOAL_REACHED_HIDDEN"

    fileprivate var part: YourPlanPart? {
        switch self {
        case .goal, .limit, .gain, .stay, .hiddenGoal, .byDate, .longWay: return .goal
        case .split: return .split
        case .days: return .days
        case .rest: return .rest
        case .bigger: return .bigger
        case .own: return .own
        default: return nil
        }
    }

    fileprivate var isWeightHidden: Bool { self == .hidden || self == .hiddenGoal || self == .reachedHidden }

    fileprivate var isReached: Bool {
        switch self {
        case .reached, .reachedLower, .reachedSet, .reachedHidden: return true
        default: return false
        }
    }
}

struct YourPlanMomentScreen: View {
    let builder: CoreBuilder
    let router: AnyRouter
    let moment: YourPlanMoment

    @State private var presenter: YourPlanPresenter?
    @State private var reached: GoalReachedPresenter?

    var body: some View {
        if let reached {
            GoalReachedView(presenter: reached)
        } else if let presenter {
            if let part = moment.part {
                YourPlanPartView(part: part, presenter: presenter)
            } else {
                YourPlanView(presenter: presenter)
            }
        } else {
            ProgressView().task {
                if moment.isReached { reached = await openReached() } else { presenter = await open() }
            }
        }
    }

    private func openReached() async -> GoalReachedPresenter {
        let presenter = GoalReachedPresenter(
            interactor: YourPlanSample(base: builder.interactor, moment: moment),
            router: CoreRouter(router: router, builder: builder)
        )
        if moment == .reachedLower { presenter.onChoicePressed(.loseWeight) }
        if moment == .reachedSet { await presenter.onSetPressed() }
        return presenter
    }

    private func open() async -> YourPlanPresenter {
        let presenter = YourPlanPresenter(
            interactor: YourPlanSample(base: builder.interactor, moment: moment),
            router: CoreRouter(router: router, builder: builder),
            delegate: YourPlanDelegate()
        )
        switch moment {
        case .changed: presenter.onPacePicked(.gentle)
        case .limit: presenter.onPacePicked(.hard)
        case .gain: presenter.objective = .gainWeight
        case .stay: presenter.objective = .maintain
        case .days: presenter.distribution = .varied
        case .byDate: presenter.isByDate = true
        case .longWay: presenter.target = 70
        case .saved:
            presenter.onPacePicked(.gentle)
            await presenter.onSavePressed()
        default: break
        }
        return presenter
    }
}

/// The app's own interactor with somebody else's plan. Nothing is kept.
@MainActor
struct YourPlanSample: GoalReachedInteractor {
    let base: CoreInteractor
    let moment: YourPlanMoment

    private let author = "sample"
    private var hasPlan: Bool { moment != .first && moment != .noWeight }
    private var isLearning: Bool { moment == .learning || !hasPlan }

    init(base: CoreInteractor, moment: YourPlanMoment) {
        self.base = base
        self.moment = moment
    }

    // MARK: - The person

    var currentUser: UserModel? {
        UserModel(
            userId: author,
            submittedDateOfBirth: Calendar.current.date(byAdding: .year, value: -34, to: Date()),
            submittedGender: .male,
            submittedHeightCentimeters: 180,
            submittedWeightKilograms: currentWeightKilograms,
            submittedExerciseFrequency: .threeToFour,
            submittedDailyActivityLevel: .moderate,
            submittedWeightUnitPreference: .kilograms
        )
    }

    var currentWeightKilograms: Double? { moment == .noWeight ? nil : moment.isReached ? 80.9 : 82.4 }

    /// Down from 85.5 kg over sixty days, to the goal in the last weeks.
    var bodyMeasurements: [BodyMeasurementEntry] {
        guard moment.isReached else { return [] }
        return (0...60).map { (day: Int) -> BodyMeasurementEntry in
            let trend: Double = max(80.6, 85.5 - Double(day) * 0.12)
            let wobble: Double = day.isMultiple(of: 3) ? 0.2 : -0.1
            return BodyMeasurementEntry(
                id: "sample-\(day)",
                authorId: author,
                weightKg: trend + wobble,
                date: Date().addingTimeInterval(Double(day - 60) * 86_400)
            )
        }
    }

    var currentGoal: WeightGoal? {
        guard hasPlan else { return nil }
        return WeightGoal(
            userId: author,
            objective: .loseWeight,
            startingWeightKg: 85.5,
            targetWeightKg: 81,
            weeklyChangeKg: 0.4,
            createdAt: Date().addingTimeInterval(-60 * 86_400),
            id: "sample-goal"
        )
    }

    var currentDietPlan: DietPlan? {
        guard hasPlan else { return nil }
        let choices = DietPlanDelegate(
            preferredDiet: .balanced,
            calorieFloor: .standard,
            calorieDistribution: .even,
            proteinIntake: .moderate,
            isFromSettings: true
        )
        let plan = computeDietPlan(delegate: choices, goal: currentGoal, expenditureKcal: Self.burnKcal, targetKcal: nil)
        // A break three days in, so that the page leads with it.
        guard moment == .onBreak,
              let start = Calendar.current.date(byAdding: .day, value: -3, to: Date()),
              let spell = plan.restSpell(burnKcal: Self.burnKcal, from: start, weeks: 2, calendar: .current) else { return plan }
        return plan.adding(spell)
    }

    var analyticsSettings: AnalyticsSettings {
        var settings = AnalyticsSettings(authorId: author)
        settings.isWeightHidden = moment.isWeightHidden
        return settings
    }

    var activeMesocycle: Mesocycle? { nil }

    var foodLogSettings: FoodLogSettings {
        var settings = FoodLogSettings(authorId: author)
        if moment == .caloriesOnly { settings.isCaloriesOnly = true }
        return settings
    }

    func saveFoodLogSettings(_ settings: FoodLogSettings) async throws { }

    // MARK: - What they burn

    /// Little enough, for the limit, that a hard pace meets it.
    private static let burnKcal: Double = 2_610

    var planningExpenditureKcal: Double { moment == .limit ? 2_150 : Self.burnKcal }

    var currentExpenditure: ExpenditureEstimate {
        ExpenditureEstimate(
            day: Date(),
            kcal: planningExpenditureKcal,
            source: isLearning ? .prior : .adaptive,
            isProvisional: isLearning,
            trendWeightKg: currentWeightKilograms,
            weeklyTrendChangeKg: isLearning ? nil : -0.4,
            loggedDays: isLearning ? 6 : 26,
            weighInCount: isLearning ? 3 : 20,
            windowDays: isLearning ? 6 : 28,
            stepAdjustmentKcal: 0
        )
    }

    var targetProposal: TargetProposal? {
        guard moment == .proposal, let kcal = currentDietPlan?.days.average?.calories else { return nil }
        return TargetProposal(
            expenditureKcal: Self.burnKcal + 120,
            currentTargetKcal: kcal,
            proposedTargetKcal: kcal + 120,
            weeklyTrendChangeKg: -0.5,
            goalWeeklyChangeKg: -0.4,
            reason: .expenditureMoved
        )
    }

    func computeDietPlan(delegate: DietPlanDelegate, goal: WeightGoal?, expenditureKcal: Double, targetKcal: Double?) -> DietPlan {
        // For the sample's person, not the app's own mock user, who weighs something else.
        base.nutritionManager.computeDietPlan(
            user: currentUser,
            delegate: delegate,
            mesocycle: base.activeMesocycle,
            expenditureKcal: expenditureKcal,
            targetKcal: targetKcal,
            goal: goal
        )
    }

    // MARK: - Nothing is saved

    func saveWholeDietPlan(_ plan: DietPlan) async throws { }
    func dismissTargetProposal() { }
    func clearDismissedTargetProposal() { }
    var isCurrentGoalReached: Bool { moment.isReached }
    func saveGoal(_ goal: WeightGoal, endingLastAs status: WeightGoal.GoalStatus) async throws { }
    @discardableResult
    func updateGoal(objective: OverarchingObjective, targetWeightKg: Double, weeklyChangeKg: Double) async throws -> WeightGoal {
        currentGoal ?? .mock()
    }
    func updateCurrentGoalId(goalId: String?) async throws { }
    func abandonGoal() async throws { }
    func saveBodyMeasurement(bodyMeasurement: BodyMeasurementEntry) async throws { }
    func updateWeight(userId: String, weight: Double, weightUnitPreference: WeightUnitPreference) async throws { }

    func trackEvent(eventName: String, parameters: [String: Any]?, type: LogType) { base.trackEvent(eventName: eventName, parameters: parameters, type: type) }
    func trackEvent(event: AnyLoggableEvent) { base.trackEvent(event: event) }
    func trackEvent(event: LoggableEvent) { base.trackEvent(event: event) }
    func trackScreenEvent(event: LoggableEvent) { base.trackScreenEvent(event: event) }
    func playHaptic(option: HapticOption) { base.playHaptic(option: option) }
    func showAppToast(_ toast: AppToast) { base.showAppToast(toast) }
}

#Preview("A new target") {
    let builder = CoreBuilder(interactor: CoreInteractor(container: DevPreview.shared.container()))
    RouterView { YourPlanMomentScreen(builder: builder, router: $0, moment: .proposal) }
}

#Preview("The goal") {
    let builder = CoreBuilder(interactor: CoreInteractor(container: DevPreview.shared.container()))
    RouterView { YourPlanMomentScreen(builder: builder, router: $0, moment: .goal) }
}
