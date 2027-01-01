//
//  YourPlanPresenter+Goal.swift
//  Compound
//

import Foundation

extension YourPlanPresenter {

    var unit: WeightUnitPreference { interactor.currentUser?.submittedWeightUnitPreference ?? .kilograms }

    var limits: GoalLimits {
        GoalLimits(weightKg: weightKg ?? 70, heightCm: interactor.currentUser?.submittedHeightCentimeters, unit: unit)
    }

    // MARK: - The goal the draft makes

    /// The saved goal while nothing about it has changed. One that keeps its start keeps its id, so the
    /// progress made so far still counts.
    var draftGoal: WeightGoal? {
        guard hasOtherGoal else { return goal }
        guard let userId = interactor.currentUser?.userId, let weightKg else { return nil }
        // One that was reached is put away as done, whatever comes next.
        let isOver = draft.startsFresh || interactor.isCurrentGoalReached
        let keeps = !isOver && (goal?.keepsStart(objective: draft.objective, targetWeightKg: draft.targetKg) ?? false)
        return WeightGoal(
            userId: userId,
            objective: draft.objective,
            startingWeightKg: keeps ? goal?.startingWeightKg ?? weightKg : weightKg,
            targetWeightKg: draft.targetKg,
            weeklyChangeKg: draft.rateKg,
            createdAt: keeps ? goal?.createdAt ?? now() : now(),
            id: keeps ? goal?.id : UUID().uuidString
        )
    }

    // MARK: - Choosing it

    /// Losing isn't among them for somebody whose weight is already near underweight.
    var objectives: [OverarchingObjective] {
        limits.canLose || draft.objective == .loseWeight ? [.loseWeight, .maintain, .gainWeight] : [.maintain, .gainWeight]
    }

    var objective: OverarchingObjective {
        get { draft.objective }
        set {
            guard newValue != draft.objective else { return }
            let limits = limits
            let start = start
            change { draft in
                draft.objective = newValue
                // Back to the goal's own figures when it is the goal's own direction.
                let isTheGoals = start.objective == newValue
                draft.targetKg = isTheGoals ? start.targetKg : limits.defaultTargetKg(newValue)
                draft.rateKg = isTheGoals ? start.rateKg : limits.defaultRateKg(newValue)
            }
            // A pace nobody picked shouldn't open on a warning that it is too fast.
            if start.objective != newValue { onMakePossiblePressed() }
        }
    }

    /// In the person's unit, for the ruler.
    var target: Double {
        get { limits.inUnit(draft.targetKg) }
        set {
            let kilograms = limits.inKg(newValue)
            let weeks = weeksAway
            change { $0.targetKg = kilograms }
            // Going by the day, the day stays and the pace gives way.
            if isByDate, canPickDate { weeksAway = weeks }
        }
    }

    /// In the person's unit a week, for the ruler.
    var rate: Double {
        get { limits.inUnit(draft.rateKg) }
        set {
            let kilograms = limits.inKg(newValue)
            change { $0.rateKg = kilograms }
        }
    }

    // MARK: - By a day

    private var distanceKg: Double { abs(draft.targetKg - (weightKg ?? draft.targetKg)) }

    /// The whole weeks between the fastest pace on the ruler and the slowest, two years at most.
    private var weeksRange: ClosedRange<Int>? {
        guard draft.objective != .maintain, distanceKg > 0 else { return nil }
        let pace = limits.rateScale(draft.objective).range
        let soonest = GoalTimeline.weeks(distanceKg: distanceKg, weeklyRateKg: limits.inKg(pace.upperBound))
        let latest = min(104, Int(distanceKg / limits.inKg(pace.lowerBound)))
        return soonest > 0 && soonest < latest ? soonest...latest : nil
    }

    var canPickDate: Bool { weeksRange != nil }

    var weeksScale: RulerScale {
        let weeks = weeksRange ?? 1...2
        return RulerScale(range: Double(weeks.lowerBound)...Double(weeks.upperBound), step: 1, marksPerNumber: 4)
    }

    /// Weeks until the goal at the pace chosen. Setting them sets the pace.
    var weeksAway: Double {
        get { Double(GoalTimeline.weeks(distanceKg: distanceKg, weeklyRateKg: draft.rateKg)) }
        set {
            guard let weeksRange, newValue.isFinite else { return }
            let weeks = min(max(newValue.rounded(), Double(weeksRange.lowerBound)), Double(weeksRange.upperBound))
            // A hair over, so that the weeks don't round up to one more.
            let rate = distanceKg / weeks * (1 + 1e-9)
            change { $0.rateKg = rate }
        }
    }

    func dayName(weeksAway weeks: Double) -> String {
        (calendar.date(byAdding: .day, value: Int(weeks) * 7, to: now()) ?? now()).formatted(.dateTime.month(.abbreviated).day())
    }

    // MARK: - A long way

    /// Somewhere to stop first, when the goal is more than a tenth of your weight away. Compound's own choice.
    var firstStopKg: Double? {
        guard draft.objective == .loseWeight, let weightKg, distanceKg > weightKg * 0.1 else { return nil }
        return limits.defaultTargetKg(.loseWeight)
    }

    func onFirstStopPressed() {
        guard let firstStopKg else { return }
        target = limits.inUnit(firstStopKg)
    }

    var pace: GoalLimits.Pace { limits.pace(draft.rateKg, draft.objective) }

    func onPacePicked(_ pace: GoalLimits.Pace) {
        let kilograms = limits.rateKg(pace, draft.objective)
        change { $0.rateKg = kilograms }
    }

    /// Only a goal under way, that began at another weight, has a start to leave behind.
    var canStartFresh: Bool {
        guard let goal, let weightKg, !draft.startsFresh, draft.objective != .maintain else { return false }
        return abs(goal.startingWeightKg - weightKg) >= 0.1
    }

    func onStartFreshPressed() {
        change { $0.startsFresh = true }
    }

    // MARK: - The limits

    /// What keeps the calories above the pace, if anything does.
    var limit: YourPlanLimit? {
        guard draft.objective == .loseWeight, hasOtherGoal || plan == nil else { return nil }
        let wanted = EnergyDensity.dailyKcal(forWeeklyChangeKg: draft.rateKg)
        let largest = NutritionTargets.maximumDeficitShare * burnKcal
        if burnKcal - min(wanted, largest) < floorKcal - 1 { return .floor(kcal: Int(floorKcal)) }
        return wanted > largest + 1 ? .quarter : nil
    }

    /// The pace the limited calories come to, in kilograms a week. Nothing when they come to no loss.
    var limitedRateKg: Double? {
        guard limit != nil, let sum = draftSum, sum.lessKcal > 0 else { return nil }
        return -sum.weeklyChangeKg
    }

    /// The fastest mark the calories can keep, when the ruler has one.
    var possibleRateKg: Double? {
        guard let limitedRateKg else { return nil }
        let scale = limits.rateScale(.loseWeight)
        let mark = ((limits.inUnit(limitedRateKg) - scale.range.lowerBound) / scale.step + 1e-6).rounded(.down)
        guard mark >= 0 else { return nil }
        return limits.inKg(scale.value(at: Int(mark)))
    }

    func onMakePossiblePressed() {
        guard let possibleRateKg else { return }
        change { $0.rateKg = possibleRateKg }
    }

    // MARK: - When

    /// About when the weight gets there: whole weeks, at the pace the calories really come to.
    var arrival: Date? { arrival(rateKg: limitedRateKg ?? draft.rateKg) }

    /// When it would have been without the limit.
    var arrivalWithoutLimit: Date? { limit == nil ? nil : arrival(rateKg: draft.rateKg) }

    private func arrival(rateKg: Double) -> Date? {
        guard draft.objective != .maintain, let weightKg, rateKg > 0, limit == nil || limitedRateKg != nil else { return nil }
        let weeks = GoalTimeline.weeks(distanceKg: draft.targetKg - weightKg, weeklyRateKg: rateKg)
        return weeks > 0 ? calendar.date(byAdding: .day, value: weeks * 7, to: now()) : nil
    }

    // MARK: - The split and the week

    func onProteinPicked(_ protein: ProteinIntake) {
        change { $0.protein = protein }
    }

    func onDietPicked(_ diet: PreferredDiet) {
        change { $0.diet = diet }
    }

    var distribution: CalorieDistribution {
        get { draft.distribution }
        set {
            let days = suggestedHighDays
            change { draft in
                draft.distribution = newValue
                if newValue == .varied, draft.highDays == nil { draft.highDays = days }
            }
        }
    }

    /// As many as the plan has workouts, spread through the week, and three without a plan.
    private var suggestedHighDays: [Int] {
        let count = interactor.activeMesocycle.map(CalorieDistribution.trainingDays(in:)) ?? 0
        return NutritionTargets.highDayIndices(count: (1...6).contains(count) ? count : 3)
    }

    /// The weekdays with more, Monday = 0. A week saved before days could be picked has them spread.
    var highDays: Set<Int> {
        guard draft.distribution == .varied else { return [] }
        return Set(draft.highDays ?? suggestedHighDays)
    }

    /// At least one day has more, and at least one has less to make up for it.
    func onDayPressed(_ day: Int) {
        guard draft.distribution == .varied else { return }
        let days = highDays.symmetricDifference([day])
        guard (1...6).contains(days.count) else {
            interactor.playHaptic(option: .warning)
            return
        }
        change { $0.highDays = days.sorted() }
    }

    // MARK: - Protein, worked out

    var proteinPerKg: Double { NutritionTargets.proteinGramsPerKg(draft.protein) }

    /// The weight protein is worked out on, which above a BMI of 30 is less than the person's own. It starts
    /// from the profile's weight, as the plan does.
    var proteinWeightKg: Double {
        NutritionTargets.referenceWeightKg(
            weightKg: bodyWeightKg,
            heightCm: interactor.currentUser?.submittedHeightCentimeters,
            goalWeightKg: draftGoal?.targetWeightKg
        )
    }

    private var bodyWeightKg: Double { interactor.currentUser?.submittedWeightKilograms ?? weightKg ?? 70 }

    var isProteinOnLessWeight: Bool { proteinWeightKg < bodyWeightKg - 0.1 }
}
