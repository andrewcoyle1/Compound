//
//  CoreInteractor+Expenditure.swift
//  Compound
//

import Foundation

extension CoreInteractor {

    // MARK: - ExpenditureEngine

    /// One estimate per day from the user's first logged day through today.
    ///
    /// The engine is pure, so everything it needs is gathered here: the three logs, the settings,
    /// the existing formula TDEE as the prior, and today. Never stored, which would have to be
    /// migrated forever. Kept in memory until a log it read changes or the day does (`Remembered`):
    /// it goes through every log there is, and one screen can ask for it several times.
    var expenditureHistory: [ExpenditureEstimate] {
        remembered.expenditure.value(on: Date()) {
            ExpenditureEngine().history(
                samples: expenditureSamples,
                priorKcal: estimateTDEE(user: currentUser),
                settings: nutritionStrategySettings,
                today: expenditureToday,
                calendar: .current,
                kcalPerKg: expenditureKcalPerKg
            )
        }
    }

    /// Today's estimate — the figure the settings screen shows and the proposal is built on.
    var currentExpenditure: ExpenditureEstimate {
        expenditureHistory.last ?? ExpenditureEngine.priorEstimate(
            day: Calendar.current.startOfDay(for: expenditureToday),
            kcal: estimateTDEE(user: currentUser)
        )
    }

    /// The energy in a kilogram of this user's weight change (`EnergyDensity`): Forbes-partitioned
    /// from their latest weight and a body fat reading from the last 90 days, else 7,700 kcal.
    ///
    /// The app cannot tell a DEXA scan from a bathroom-scale reading, so "recent" is the only trust
    /// test it can apply; 90 days is a design choice. Within the closed loop the figure largely
    /// cancels out of the target, so an imperfect reading mostly moves the displayed estimate.
    var expenditureKcalPerKg: Double {
        let live = bodyMeasurements.filter { $0.deletedAt == nil }
        let cutoff = Calendar.current.date(byAdding: .day, value: -Self.trustedBodyFatDays, to: Date()) ?? .distantPast
        let bodyFat = live
            .filter { $0.date >= cutoff && ($0.bodyFatPercentage ?? 0) > 0 }
            .max { $0.date < $1.date }?
            .bodyFatPercentage
        let weight = live
            .filter { ($0.weightKg ?? 0) > 0 }
            .max { $0.date < $1.date }?
            .weightKg ?? currentUser?.submittedWeightKilograms
        return EnergyDensity.kcalPerKg(weightKg: weight, bodyFatPercent: bodyFat)
    }

    /// How old a body fat reading may be and still set the energy density.
    static let trustedBodyFatDays = 90

    /// The day the estimate is for — which during an open logging break is the day the break
    /// began.
    ///
    /// Freezing the estimate there is the honest reading of a break: the history stops where the
    /// data stopped. Letting it run on would show a number sliding towards the prior every day,
    /// which looks like the algorithm learning something when in fact nobody told it anything.
    private var expenditureToday: Date {
        openLoggingBreak?.startDate ?? Date()
    }

    private var expenditureSamples: [DailySample] {
        ExpenditureSampleBuilder.samples(
            mealLogs: userMeals,
            measurements: bodyMeasurements,
            steps: stepsHistory,
            annotations: nutritionDayAnnotations,
            loggingBreak: loggingBreak,
            today: expenditureToday
        )
    }

    // MARK: - TargetProposal

    /// The pending suggestion that the calorie target should move, or nil when there is nothing
    /// worth saying.
    var targetProposal: TargetProposal? {
        // A break is a break. Proposing new targets to somebody who has explicitly stopped
        // logging is the one moment the propose-and-confirm contract turns into nagging.
        // A reached goal waits for the person to pick what comes next, and until then its rate is past use.
        guard openLoggingBreak == nil, !isCurrentGoalReached, !isTargetHeld else { return nil }
        return TargetProposal.make(
            estimate: currentExpenditure,
            plan: currentDietPlan,
            goal: currentGoal,
            settings: nutritionStrategySettings,
            dismissedKcal: dismissedTargetProposalKcal,
            kcalPerKg: expenditureKcalPerKg,
            gender: currentUser?.submittedGender
        )
    }

    /// The numbers are the person's own, or they are eating more for a while on purpose.
    private var isTargetHeld: Bool {
        currentDietPlan?.isOwn == true || currentDietPlan?.spell(on: Date().dayKey) != nil
    }

    /// Set instead of a proposal when the target would come down but the user has been eating
    /// well above it: the honest message is about adherence, not a lower number.
    var adherenceNote: AdherenceNote? {
        guard openLoggingBreak == nil, !isCurrentGoalReached, !isTargetHeld else { return nil }
        return AdherenceNote.make(
            estimate: currentExpenditure,
            plan: currentDietPlan,
            goal: currentGoal,
            settings: nutritionStrategySettings,
            kcalPerKg: expenditureKcalPerKg,
            gender: currentUser?.submittedGender
        )
    }

    /// Recomputes the plan at the proposed target and saves it.
    ///
    /// Both figures go in, because they are not the same number: the target carries the goal's
    /// rate and the floor, the expenditure carries neither. The plan keeps the expenditure in
    /// `tdeeEstimate` so a later check-in can tell an estimate that has drifted from adherence
    /// that has.
    func acceptTargetProposal() async throws {
        guard let proposal = targetProposal, let plan = currentDietPlan else { return }
        let updated = nutritionManager.computeDietPlan(
            user: currentUser,
            delegate: DietPlanDelegate(plan: plan),
            mesocycle: activeMesocycle,
            expenditureKcal: proposal.expenditureKcal,
            targetKcal: proposal.proposedTargetKcal
        )
        try await saveDietPlan(updated)
        clearDismissedTargetProposal()
    }

    /// What a new calorie target is worked out from (`ExpenditureEstimate.planningKcal`).
    var planningExpenditureKcal: Double {
        currentExpenditure.planningKcal(
            planKcal: currentDietPlan?.tdeeEstimate,
            formulaKcal: estimateTDEE(user: currentUser),
            isFixed: nutritionStrategySettings.calculationMode == .fixed
        )
    }

    /// Rebuilds the diet plan for a goal just set or edited, so the goal changes what to eat today
    /// rather than waiting for a check-in. Only the calories move: the plan's diet choices stay.
    ///
    /// `goal` is passed in rather than read from `currentGoal`, which updates when the listener
    /// next emits.
    func applyGoalToDietPlan(_ goal: WeightGoal) async throws {
        guard let plan = currentDietPlan else { return }
        let updated = nutritionManager.computeDietPlan(
            user: currentUser,
            delegate: DietPlanDelegate(plan: plan),
            mesocycle: activeMesocycle,
            expenditureKcal: planningExpenditureKcal,
            goal: goal
        )
        try await saveDietPlan(updated)
        clearDismissedTargetProposal()
    }

    /// Remembers the figure waved away, so the same card does not come back tomorrow.
    func dismissTargetProposal() {
        guard let proposal = targetProposal else { return }
        UserDefaults.standard.set(proposal.proposedTargetKcal, forKey: dismissedTargetProposalKey)
    }

    private var dismissedTargetProposalKey: String {
        TargetProposal.dismissedDefaultsKey(userId: userId)
    }

    private var dismissedTargetProposalKcal: Double? {
        let key = dismissedTargetProposalKey
        guard UserDefaults.standard.object(forKey: key) != nil else { return nil }
        return UserDefaults.standard.double(forKey: key)
    }

    func clearDismissedTargetProposal() {
        UserDefaults.standard.removeObject(forKey: dismissedTargetProposalKey)
    }

    // MARK: - Check-in

    /// Whether the weekly check-in is waiting, and for which week.
    var checkInState: CheckInState {
        CheckInSchedule.state(
            today: Date(),
            settings: nutritionStrategySettings,
            record: checkInRecord,
            break: loggingBreak,
            calendar: .current
        )
    }
}

extension DietPlanDelegate {

    /// The selections a saved plan was built from, so recomputing it changes only the calories.
    ///
    /// `DietPlan` stores them as raw strings; anything unreadable falls back to the same default
    /// the onboarding picker starts on rather than silently changing the user's diet shape.
    init(plan: DietPlan) {
        self.init(
            preferredDiet: PreferredDiet(rawValue: plan.preferredDiet) ?? .balanced,
            calorieFloor: CalorieFloor(rawValue: plan.calorieFloor) ?? .standard,
            calorieDistribution: CalorieDistribution(rawValue: plan.calorieDistribution) ?? .even,
            proteinIntake: ProteinIntake(rawValue: plan.proteinIntake) ?? .moderate,
            isFromSettings: true,
            highDays: plan.highDays
        )
    }
}
