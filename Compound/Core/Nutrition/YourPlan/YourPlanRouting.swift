//
//  YourPlanRouting.swift
//  Compound
//

import SwiftUI

struct YourPlanDelegate {
    /// Opens on the goal, with the plan behind it.
    var opensGoal = false
    /// A goal is saved even when it is to hold, for somebody who has none.
    var needsGoal = false
    /// Opens on protein, carbs and fat, with the plan behind it.
    var opensSplit = false
}

/// What can be changed on a page of its own.
enum YourPlanPart: String, Equatable {
    case goal, split, days, rest, bigger, own
}

@MainActor
protocol YourPlanInteractor: GlobalInteractor {
    var currentUser: UserModel? { get }
    var currentGoal: WeightGoal? { get }
    var currentDietPlan: DietPlan? { get }
    var currentWeightKilograms: Double? { get }
    var currentExpenditure: ExpenditureEstimate { get }
    var planningExpenditureKcal: Double { get }
    var targetProposal: TargetProposal? { get }
    var analyticsSettings: AnalyticsSettings { get }
    var activeMesocycle: Mesocycle? { get }
    var foodLogSettings: FoodLogSettings { get }
    func saveFoodLogSettings(_ settings: FoodLogSettings) async throws

    func computeDietPlan(delegate: DietPlanDelegate, goal: WeightGoal?, expenditureKcal: Double, targetKcal: Double?) -> DietPlan
    func saveWholeDietPlan(_ plan: DietPlan) async throws
    func dismissTargetProposal()
    func clearDismissedTargetProposal()

    /// The goal's weight was reached, so another takes its place as one that was completed.
    var isCurrentGoalReached: Bool { get }
    func saveGoal(_ goal: WeightGoal, endingLastAs status: WeightGoal.GoalStatus) async throws
    @discardableResult
    func updateGoal(objective: OverarchingObjective, targetWeightKg: Double, weeklyChangeKg: Double) async throws -> WeightGoal
    func updateCurrentGoalId(goalId: String?) async throws
    func abandonGoal() async throws

    func saveBodyMeasurement(bodyMeasurement: BodyMeasurementEntry) async throws
    func updateWeight(userId: String, weight: Double, weightUnitPreference: WeightUnitPreference) async throws
}

extension CoreInteractor: YourPlanInteractor { }

/// Your Plan, for the screens that lead to it.
@MainActor
protocol YourPlanEntryRouter: GlobalRouter {
    func showYourPlanView(delegate: YourPlanDelegate)
}

@MainActor
protocol YourPlanRouter: GlobalRouter {
    /// One part of the plan, on the same presenter: nothing is saved until the plan is.
    func showYourPlanPart(_ part: YourPlanPart, presenter: YourPlanPresenter)
    func showLogWeightView()
}

extension CoreRouter: YourPlanRouter, YourPlanEntryRouter { }

extension CoreBuilder {
    func yourPlanView(router: AnyRouter, delegate: YourPlanDelegate) -> some View {
        afterAboutYou(router: router) {
            YourPlanView(
                presenter: YourPlanPresenter(
                    interactor: interactor,
                    router: CoreRouter(router: router, builder: self),
                    delegate: delegate
                )
            )
        }
    }
}

extension CoreRouter {
    /// On top, for a second page that asks with the first one's router, as the energy balance's plan page does.
    func showYourPlanView(delegate: YourPlanDelegate) {
        router.showScreen(.push, location: .append) { router in
            builder.yourPlanView(router: router, delegate: delegate)
        }
    }

    func showYourPlanPart(_ part: YourPlanPart, presenter: YourPlanPresenter) {
        router.showScreen(.push) { _ in
            YourPlanPartView(part: part, presenter: presenter)
        }
    }
}
