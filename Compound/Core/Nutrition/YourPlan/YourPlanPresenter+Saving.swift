//
//  YourPlanPresenter+Saving.swift
//  Compound
//

import Foundation

extension YourPlanPresenter {

    private var today: String { now().dayKey }

    private var tomorrow: String {
        (calendar.date(byAdding: .day, value: 1, to: now()) ?? now()).dayKey
    }

    // MARK: - Saving

    /// Saves what is on the screen. It begins tomorrow, except the first plan, which has no other to wait for.
    func onSavePressed() async {
        guard let drafted else { return }
        await save(drafted, goal: hasOtherGoal ? draftGoal : nil)
    }

    /// The suggested target, from tomorrow.
    func onProposalAccepted() async {
        guard let proposal, let plan else { return }
        await save(interactor.computeDietPlan(
            delegate: DietPlanDelegate(plan: plan),
            goal: goal,
            expenditureKcal: proposal.expenditureKcal,
            targetKcal: proposal.proposedTargetKcal
        ), goal: nil)
    }

    /// The same figure isn't suggested again.
    func onProposalKept() {
        interactor.dismissTargetProposal()
        interactor.trackEvent(event: Event.proposalKept)
        proposal = nil
    }

    private func save(_ new: DietPlan, goal newGoal: WeightGoal?) async {
        guard !isSaving else { return }
        isSaving = true
        defer { isSaving = false }
        let before = Saved(plan: new, planBefore: plan, goalBefore: goal, goalChanged: newGoal != nil, startsToday: plan == nil)
        let whole = new.replacing(plan, from: plan == nil ? today : tomorrow)
        do {
            if let newGoal { try await write(newGoal) }
            try await interactor.saveWholeDietPlan(whole)
        } catch {
            fail(error, title: String(localized: "Unable to Save Your Plan"))
            return
        }
        interactor.clearDismissedTargetProposal()
        interactor.trackEvent(event: Event.saved(goalChanged: newGoal != nil, isFirst: plan == nil))
        interactor.playHaptic(option: .success)
        plan = whole
        if let newGoal { goal = newGoal }
        proposal = nil
        settle()
        saved = before
    }

    /// A goal that keeps its start is edited; any other is a new one, and the old is marked completed if
    /// it was reached, and abandoned if not.
    private func write(_ new: WeightGoal) async throws {
        if new.id == goal?.id {
            try await interactor.updateGoal(
                objective: new.objective,
                targetWeightKg: new.targetWeightKg,
                weeklyChangeKg: new.weeklyChangeKg
            )
        } else {
            try await interactor.saveGoal(new, endingLastAs: interactor.isCurrentGoalReached ? .completed : .abandoned)
            try await interactor.updateCurrentGoalId(goalId: new.id)
        }
    }

    // MARK: - After saving

    func onStartTodayPressed() async {
        guard !isSaving, let saved, !saved.startsToday else { return }
        isSaving = true
        defer { isSaving = false }
        let whole = saved.plan.replacing(saved.planBefore, from: today)
        do {
            try await interactor.saveWholeDietPlan(whole)
        } catch {
            fail(error, title: String(localized: "Unable to Save Your Plan"))
            return
        }
        interactor.trackEvent(event: Event.startedToday)
        interactor.playHaptic(option: .success)
        plan = whole
        self.saved?.startsToday = true
    }

    /// Before saving, back to the plan. After it, the plan and the goal go back to what they were.
    func onUndoPressed() async {
        interactor.trackEvent(event: Event.undone)
        guard let saved else {
            settle()
            return
        }
        guard !isSaving, let planBefore = saved.planBefore else { return }
        isSaving = true
        defer { isSaving = false }
        do {
            if saved.goalChanged { try await putBack(saved.goalBefore) }
            try await interactor.saveWholeDietPlan(planBefore)
        } catch {
            fail(error, title: String(localized: "Unable to Save Your Plan"))
            return
        }
        interactor.playHaptic(option: .success)
        plan = planBefore
        goal = saved.goalBefore
        self.saved = nil
        settle()
    }

    private func putBack(_ old: WeightGoal?) async throws {
        guard let old else {
            try await interactor.abandonGoal()
            try await interactor.updateCurrentGoalId(goalId: nil)
            return
        }
        try await write(old)
    }
}
