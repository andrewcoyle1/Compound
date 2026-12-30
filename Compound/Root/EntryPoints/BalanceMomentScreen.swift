//
//  BalanceMomentScreen.swift
//  Compound
//
//  The energy balance at one moment, for screenshots and previews: the same screen on days made up here.
//

import SwiftUI

/// Named by the launch argument that opens it, which `scripts/screenshots.sh` finds here.
enum BalanceMoment: String, CaseIterable {
    case under = "STARTSCREEN_BALANCE_UNDER"
    case dayPicked = "STARTSCREEN_BALANCE_DAY"
    case halfLogged = "STARTSCREEN_BALANCE_HALF_LOGGED"
    case weeks = "STARTSCREEN_BALANCE_WEEKS"
    case even = "STARTSCREEN_BALANCE_EVEN"
    case learning = "STARTSCREEN_BALANCE_LEARNING"
    case tooFew = "STARTSCREEN_BALANCE_TOO_FEW"
    case besidePlan = "STARTSCREEN_BALANCE_BESIDE_PLAN"
    case scale = "STARTSCREEN_BALANCE_SCALE"
}

struct BalanceMomentScreen: View {
    let builder: CoreBuilder
    let router: AnyRouter
    let moment: BalanceMoment

    @State private var presenter: EnergyBalancePresenter?

    var body: some View {
        if let presenter {
            switch moment {
            case .besidePlan: BalancePlanView(presenter: presenter)
            case .scale: BalanceScaleView(presenter: presenter)
            default: EnergyBalanceView(presenter: presenter, delegate: EnergyBalanceDelegate())
            }
        } else {
            ProgressView().task { open() }
        }
    }

    private func open() {
        let sample = BalanceSample(base: builder.interactor, moment: moment)
        let presenter = EnergyBalancePresenter(interactor: sample, router: CoreRouter(router: router, builder: builder))
        switch moment {
        case .dayPicked: presenter.onBarPressed(sample.day(3))
        case .halfLogged: presenter.onBarPressed(sample.day(2))
        case .weeks: presenter.onSpanPicked(.weeks)
        default: break
        }
        self.presenter = presenter
    }
}

/// The app's own interactor with somebody else's days.
@MainActor
struct BalanceSample: EnergyBalanceInteractor {
    let base: CoreInteractor
    let moment: BalanceMoment

    private static let burned = 2_450.0

    func day(_ ago: Int) -> Date {
        let calendar = Calendar.current
        let today = calendar.startOfDay(for: Date())
        return calendar.date(byAdding: .day, value: -ago, to: today) ?? today
    }

    // MARK: - Made up

    private func eaten(_ ago: Int) -> Double? {
        if ago == 0 { return 620 }
        if moment == .tooFew, ago > 3 { return nil }
        if moment == .halfLogged, ago == 2 { return 340 }
        let wobble = (sin(Double(ago) * 2.7) * 140).rounded()
        switch moment {
        case .even: return Self.burned + wobble - 40
        case .scale: return 1_780 + wobble / 2
        case .besidePlan: return ago == 3 ? 3_700 : 2_030 + wobble / 2
        default: return ago == 3 ? 2_900 : 1_980 + wobble
        }
    }

    var foodDays: FoodDays {
        let meals = (0...90).compactMap { ago in
            eaten(ago).map { kcal in
                MealLogModel(
                    mealId: "sample-\(ago)", authorId: "sample", dayKey: day(ago).dayKey, date: day(ago),
                    items: [MealItemModel(
                        itemId: "sample-\(ago)", sourceType: .ingredient, sourceId: "sample", displayName: "Lunch",
                        amount: 1, unit: "serving", nutrients: [.calories: kcal]
                    )]
                )
            }
        }
        return FoodDays(meals: meals) { _ in Self.burned }
    }

    private func estimate(_ ago: Int) -> ExpenditureEstimate {
        let isLearning = moment == .learning
        return ExpenditureEstimate(
            day: day(ago), kcal: Self.burned, source: isLearning ? .prior : .adaptive, isProvisional: isLearning,
            trendWeightKg: moment == .scale ? 82 : 82 + Double(ago) * 0.05, weeklyTrendChangeKg: -0.35,
            loggedDays: 26, weighInCount: 24, windowDays: 28, stepAdjustmentKcal: 0, sdKcal: 95
        )
    }

    var expenditureHistory: [ExpenditureEstimate] { (1...90).reversed().map(estimate) }
    var currentExpenditure: ExpenditureEstimate { estimate(0) }
    var expenditureKcalPerKg: Double { 7_700 }
    var bodyMeasurements: [BodyMeasurementEntry] { [] }
    var currentUser: UserModel? { base.currentUser }
    var draftMeal: MealLogModel? { nil }
    var analyticsSettings: AnalyticsSettings { AnalyticsSettings(authorId: "sample") }

    var currentGoal: WeightGoal? {
        WeightGoal(
            userId: "sample", objective: moment == .even ? .maintain : .loseWeight, startingWeightKg: 88,
            targetWeightKg: moment == .even ? 82 : 78, weeklyChangeKg: 0.4, createdAt: day(120)
        )
    }

    var currentDietPlan: DietPlan? {
        DietPlan(
            planId: "sample", userId: "sample", createdAt: day(120), tdeeEstimate: Self.burned, preferredDiet: PreferredDiet.balanced.rawValue,
            calorieFloor: CalorieFloor.standard.rawValue, trainingType: "moderate", calorieDistribution: CalorieDistribution.even.rawValue,
            proteinIntake: ProteinIntake.moderate.rawValue,
            days: Array(
                repeating: DailyMacroTarget(calories: moment == .even ? Self.burned : 2_000, proteinGrams: 160, carbGrams: 190, fatGrams: 65),
                count: 7
            )
        )
    }

    func trackEvent(eventName: String, parameters: [String: Any]?, type: LogType) { base.trackEvent(eventName: eventName, parameters: parameters, type: type) }
    func trackEvent(event: AnyLoggableEvent) { base.trackEvent(event: event) }
    func trackEvent(event: LoggableEvent) { base.trackEvent(event: event) }
    func trackScreenEvent(event: LoggableEvent) { base.trackScreenEvent(event: event) }
    func playHaptic(option: HapticOption) { base.playHaptic(option: option) }
    func showAppToast(_ toast: AppToast) { base.showAppToast(toast) }
}

#Preview("Under") {
    let builder = CoreBuilder(interactor: CoreInteractor(container: DevPreview.shared.container()))
    RouterView { BalanceMomentScreen(builder: builder, router: $0, moment: .under) }
}
