//
//  GoalSummaryPresenter.swift
//  Compound
//
//  Created by Andrew Coyle on 28/10/2025.
//

import SwiftUI

@Observable
@MainActor
class GoalSummaryPresenter {
    private let interactor: GoalSummaryInteractor
    private let router: GoalSummaryRouter

    let isStandaloneMode: Bool

    var isLoading: Bool = false
    var goalCreated: Bool = false
        
    init(
        interactor: GoalSummaryInteractor,
        router: GoalSummaryRouter,
        isStandaloneMode: Bool = false
    ) {
        self.interactor = interactor
        self.router = router
        self.isStandaloneMode = isStandaloneMode
    }

    func onViewAppear() {
        interactor.trackScreenEvent(event: Event.onAppear(isOnboarding: !isStandaloneMode))
    }

    func onViewDisappear() {
        interactor.trackEvent(event: Event.onDisappear(isOnboarding: !isStandaloneMode))
    }
    
    /// Standalone mode, where the flow is a sheet of its own rather than a step of onboarding.
    ///
    /// The goal is saved first and the sheet closed only once it is, so a user whose save fails
    /// sees the alert on the screen they were on rather than back where they started.
    func onCompletePressed(delegate: GoalSummaryDelegate) {
        Task {
            await saveGoal(delegate: delegate, onSuccess: { [weak self] in self?.router.dismissEnvironment() })
        }
    }

    func onContinuePressed(delegate: GoalSummaryDelegate) {
        Task {
            await saveGoal(delegate: delegate, onSuccess: { [weak self] in self?.handleNavigation() })
        }
    }

    /// Writes the goal, then does whatever the screen it was pressed from does next.
    ///
    /// `isLoading` gates both buttons, so it has to be set before the write and cleared on every
    /// way out of it — including the two that alert. It used to be cleared by a `defer` in the
    /// synchronous caller, which ran before the write had even started.
    private func saveGoal(delegate: GoalSummaryDelegate, onSuccess: @MainActor () -> Void) async {
        interactor.trackEvent(event: Event.goalSaveStart)
        isLoading = true
        defer { isLoading = false }

        guard let user = interactor.currentUser,
              let startingWeight = interactor.currentWeightKilograms else {
            router.showSimpleAlert(
                title: String(localized: "Unable to save your Goal"),
                subtitle: "Current weight not available."
            )
            return
        }

        do {
            if let editing = delegate.editingGoal,
               editing.keepsStart(objective: delegate.overarchingObjective, targetWeightKg: delegate.targetWeight) {
                // Editing keeps where the goal started; only what it aims for changes. A change of
                // direction falls through to a new goal from today's weight.
                let edited = try await interactor.updateGoal(
                    objective: delegate.overarchingObjective,
                    targetWeightKg: delegate.targetWeight,
                    weeklyChangeKg: delegate.weightChangeRate
                )
                await applyToDietPlan(edited)
                goalCreated = true
                interactor.trackEvent(event: Event.goalSaveSuccess)
                interactor.playHaptic(option: .success)
                onSuccess()
                return
            }
            // Create goal in subcollection with frozen starting weight
            let goal = WeightGoal(
                userId: user.userId,
                objective: delegate.overarchingObjective,
                startingWeightKg: startingWeight,
                targetWeightKg: delegate.targetWeight,
                weeklyChangeKg: delegate.weightChangeRate,
                // Its own document: a written goal cannot be changed, only replaced.
                id: UUID().uuidString
            )
            try await interactor.saveGoal(goal)

            // Update user's currentGoalId reference
            try await interactor.updateCurrentGoalId(goalId: goal.id)
            await applyToDietPlan(goal)

            goalCreated = true
            interactor.trackEvent(event: Event.goalSaveSuccess)
            interactor.playHaptic(option: .success)

            onSuccess()
        } catch {
            interactor.trackEvent(event: Event.goalSaveFail(error: error))
            interactor.playHaptic(option: .error)
            router.showSimpleAlert(
                title: String(localized: "Unable to save your Goal"),
                subtitle: "Please check your internet connection and try again."
            )
        }
    }
    
    /// The goal sets the calorie target from now, not from the next check-in. A failure leaves the
    /// goal saved and the old targets in place, which the next check-in corrects; it is logged
    /// rather than shown, since the goal itself did save.
    private func applyToDietPlan(_ goal: WeightGoal) async {
        do {
            try await interactor.applyGoalToDietPlan(goal)
        } catch {
            interactor.trackEvent(event: Event.applyToDietPlanFail(error: error))
        }
    }

    // MARK: Handle Navigation
    func handleNavigation() {
        // Navigate based on user's inferred onboarding step
        if let currentUser = interactor.currentUser {
            let step = currentUser.inferredOnboardingStep
            interactor.trackEvent(event: Event.navigate)
            route(to: step)
        }
    }

    private func route(to step: OnboardingStep) {
        router.routeToOnboardingStep(step, onComplete: handleNavigation)
    }

    // MARK: - Computed Properties
    
    var currentWeight: Double? {
        interactor.currentWeightKilograms
    }
    
    var weightUnit: WeightUnitPreference {
        interactor.currentUser?.submittedWeightUnitPreference ?? .kilograms
    }
    
    func weightDifference(targetWeight: Double?) -> Double {
        guard let current = currentWeight else { return 0 }
        guard let target = targetWeight else { return 0 }
        return target - current
    }
    
    /// Zero when there is no journey to estimate.
    ///
    /// "Maintain" reaches this screen with the current weight as its own target and a weekly rate
    /// of zero, so the division is 0 / 0 — NaN, which traps when converted to an `Int` and took the
    /// screen down as it drew. A rate of zero towards a different target is infinite for the same
    /// reason. The view already reads zero as "maintaining current weight", so that is the answer.
    func estimatedWeeks(delegate: GoalSummaryDelegate) -> Int {
        GoalTimeline.weeks(distanceKg: weightDifference(targetWeight: delegate.targetWeight), weeklyRateKg: delegate.weightChangeRate)
    }
    
    func estimatedMonths(delegate: GoalSummaryDelegate) -> Int {
        Int(ceil(Double(estimatedWeeks(delegate: delegate)) / 4.33))
    }
    
    func formatWeight(_ weight: Double, unit: WeightUnitPreference) -> String {
        Format.weight(kg: weight, unit: unit)
    }

    func weeklyRateText(delegate: GoalSummaryDelegate) -> String {
        String(localized: "\(formatWeight(delegate.weightChangeRate, unit: weightUnit)) / week")
    }

    /// `%lld weeks (%lld months)` has no plural variation to fall back on, so "1 weeks (1 months)"
    /// read wrong — this spells out the singular case instead of relying on one.
    func estimatedTimelineText(delegate: GoalSummaryDelegate) -> String {
        let weeks = estimatedWeeks(delegate: delegate)
        let months = estimatedMonths(delegate: delegate)
        let weeksText = weeks == 1 ? String(localized: "1 week") : String(localized: "\(weeks) weeks")
        let monthsText = months == 1 ? String(localized: "1 month") : String(localized: "\(months) months")
        return String(localized: "\(weeksText) (\(monthsText))")
    }

    /// The signed change from the current to the target weight, and its direction, so the summary
    /// can pair its colour with an arrow. Nil when there is no change to show.
    func weightChange(targetWeight: Double) -> (text: String, isGain: Bool)? {
        let difference = weightDifference(targetWeight: targetWeight)
        guard difference != 0 else { return nil }
        let sign = difference > 0 ? "+" : "\u{2212}"
        return (sign + formatWeight(abs(difference), unit: weightUnit), difference > 0)
    }
    
    // Switches on the enum, not a localized description — `description` reads "Perder peso" in
    // Spanish, so the old `.contains("lose")` check never matched and every goal got the "gain"
    // icon and message.
    func objectiveIcon(objective: OverarchingObjective) -> String {
        switch objective {
        case .loseWeight: return "arrow.down.circle.fill"
        case .maintain: return "equal.circle.fill"
        case .gainWeight: return "arrow.up.circle.fill"
        }
    }

    func motivationalMessage(objective: OverarchingObjective) -> String {
        switch objective {
        case .loseWeight:
            return String(localized: "Every step you take towards your goal is progress. Stay consistent with your nutrition and exercise, and you'll reach your target weight. Remember, sustainable changes lead to lasting results.")
        case .maintain:
            return String(localized: "Maintaining your current weight is a fantastic goal! Focus on balanced nutrition and regular activity to keep your body healthy and strong. Consistency is key to long-term success.")
        case .gainWeight:
            return String(localized: "Building healthy weight takes time and dedication. Focus on nutrient-dense foods and progressive strength training. Your body will thank you for the consistent effort.")
        }
    }

    enum Event: LoggableEvent {
        /// `isOnboarding` is false when the step was opened after onboarding, from Settings, Profile
        /// or Progress, so the onboarding funnel can leave those visits out.
        case onAppear(isOnboarding: Bool)
        case onDisappear(isOnboarding: Bool)
        case goalSaveStart
        case goalSaveSuccess
        case goalSaveFail(error: Error)
        case applyToDietPlanFail(error: Error)
        case navigate

        var eventName: String {
            switch self {
            case .onAppear: return "GoalSummaryView_Appear"
            case .onDisappear: return "GoalSummaryView_Disappear"
            case .goalSaveStart:    return "Onboarding_Goal_Save_Start"
            case .goalSaveSuccess:  return "Onboarding_Goal_Save_Success"
            case .goalSaveFail:     return "Onboarding_Goal_Save_Fail"
            case .applyToDietPlanFail: return "Onboarding_Goal_ApplyToDietPlan_Fail"
            case .navigate:         return "Onboarding_Goal_Navigation"
            }
        }
        
        var parameters: [String: Any]? {
            switch self {
            case .onAppear(let isOnboarding), .onDisappear(let isOnboarding):
                return ["is_onboarding": isOnboarding]
            case let .goalSaveFail(error), let .applyToDietPlanFail(error):
                return error.eventParameters
            default:
                return nil
            }
        }
        
        var type: LogType {
            switch self {
            case .goalSaveFail, .applyToDietPlanFail:
                return .severe
            case .navigate:
                return .info
            default:
                return .analytic
            }
        }
    }
}
