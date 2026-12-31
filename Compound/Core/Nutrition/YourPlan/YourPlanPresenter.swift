//
//  YourPlanPresenter.swift
//  Compound
//

import SwiftUI

/// Your Plan: what to eat, drawn as the sum it is. Every part of the sum is changed on its own page, and
/// nothing is saved until Save. A new target begins tomorrow, unless today is asked for.
@Observable
@MainActor
final class YourPlanPresenter {
    let interactor: YourPlanInteractor
    let router: YourPlanRouter
    let calendar: Calendar
    let now: () -> Date
    private let delegate: YourPlanDelegate

    /// What the screen is for just now.
    enum Stage: Equatable {
        /// Nothing can be worked out without a weight.
        case noWeight
        /// There is no plan yet.
        case first
        /// The app suggests another target.
        case proposal
        case plan
        /// Something was changed and isn't saved.
        case changed
        case saved
    }

    /// What was saved, and what it took the place of.
    struct Saved: Equatable {
        let plan: DietPlan
        let planBefore: DietPlan?
        let goalBefore: WeightGoal?
        let goalChanged: Bool
        var startsToday: Bool
    }

    // The plan and goal as last read or saved here: a listener may be a moment behind.
    var plan: DietPlan?
    var goal: WeightGoal?
    private(set) var weightKg: Double?
    /// What the plan is worked out on. Read once, since it runs over every logged day.
    private(set) var burnKcal: Double = 0
    private(set) var estimate: ExpenditureEstimate?
    var proposal: TargetProposal?

    /// The choices as the plan has them, and as they are on the screen.
    private(set) var start: YourPlanDraft
    private(set) var draft: YourPlanDraft
    /// The week the draft comes to.
    private(set) var drafted: DietPlan?
    var saved: Saved?
    var isSaving = false

    /// The ruler for somebody whose weight isn't known, in their unit.
    var firstWeight: Double
    var isWhyProteinShown = false

    // What the pages of `+Spells` have on them.
    var breakWeeks = 2
    var biggerIndex = 0
    var biggerKcal: Double?
    var own: OwnNumbers?
    /// Goes up when one of those pages has saved, and can close.
    var partDone = 0
    /// The goal is set by the day to be there, and the pace follows.
    var isByDate = false
    private var hasOpened = false
    /// The goal page was opened to choose a first goal, so what it says counts even when it is to hold.
    private var choosesFirstGoal = false

    init(
        interactor: YourPlanInteractor,
        router: YourPlanRouter,
        delegate: YourPlanDelegate,
        calendar: Calendar = .current,
        now: @escaping () -> Date = { Date() }
    ) {
        self.interactor = interactor
        self.router = router
        self.delegate = delegate
        self.calendar = calendar
        self.now = now
        let empty = YourPlanDraft(goal: nil, plan: nil, weightKg: 0)
        start = empty
        draft = empty
        firstWeight = interactor.currentUser?.submittedWeightUnitPreference == .pounds ? 175 : 80
        load()
    }

    /// Reads everything again, dropping what isn't saved.
    func load() {
        plan = interactor.currentDietPlan.flatMap { $0.days.isEmpty ? nil : $0 }
        goal = interactor.currentGoal.flatMap { $0.status == .active ? $0 : nil }
        weightKg = interactor.currentWeightKilograms.flatMap { $0.isFinite && $0 > 0 ? $0 : nil }
        burnKcal = interactor.planningExpenditureKcal
        estimate = interactor.currentExpenditure
        proposal = interactor.targetProposal
        settle()
    }

    /// Starts the choices from the plan and the goal held here.
    func settle() {
        start = YourPlanDraft(goal: goal, plan: plan, weightKg: weightKg ?? 0)
        draft = start
        choosesFirstGoal = false
        redraft()
    }

    func change(_ edit: (inout YourPlanDraft) -> Void) {
        var next = draft
        edit(&next)
        guard next != draft else { return }
        saved = nil
        draft = next
        redraft()
    }

    /// The calories move only with the goal. Another diet, protein or week keeps the target it had.
    private func redraft() {
        guard weightKg != nil else {
            drafted = nil
            return
        }
        let keepsTarget = plan != nil && !hasOtherGoal
        // Numbers of one's own don't follow the goal or the diet.
        if let plan, plan.isOwn == true {
            drafted = plan
            return
        }
        drafted = interactor.computeDietPlan(
            delegate: choices,
            goal: draftGoal,
            expenditureKcal: burnKcal,
            targetKcal: keepsTarget ? plan?.days.average?.calories : nil
        )
    }

    var choices: DietPlanDelegate { draft.choices(floor: floorChoice) }

    private var floorChoice: CalorieFloor { plan.flatMap { CalorieFloor(rawValue: $0.calorieFloor) } ?? .standard }

    var floorKcal: Double { floorChoice.minimumValue(for: interactor.currentUser?.submittedGender) }

    // MARK: - Where it stands

    var isChanged: Bool { draft != start || choosesFirstGoal }
    var hasOtherGoal: Bool { draft.hasOtherGoal(than: start) || choosesFirstGoal }

    var stage: Stage {
        if weightKg == nil { return .noWeight }
        if saved != nil { return .saved }
        if plan == nil { return .first }
        if isChanged { return .changed }
        return proposal == nil ? .plan : .proposal
    }

    /// What the app has to go on is a formula, not this person's own logs.
    var isLearning: Bool { estimate.map { $0.isProvisional && $0.source != .fixed } ?? false }

    var isWeightHidden: Bool { interactor.analyticsSettings.isWeightHidden }

    // MARK: - The sum

    /// The sum on the screen: the draft's, or the suggested one while there is a suggestion to answer.
    var sum: YourPlanSum? {
        switch stage {
        case .noWeight: return nil
        case .proposal: return proposedPlan.flatMap { proposed in proposal.map { YourPlanSum(burnKcal: $0.expenditureKcal, days: proposed.days) } }
        case .plan: return plan.map { YourPlanSum(burnKcal: burnKcal, days: $0.days) }
        case .first, .changed: return draftSum
        case .saved: return saved.map { YourPlanSum(burnKcal: burnKcal, days: $0.plan.days) }
        }
    }

    var draftSum: YourPlanSum? { drafted.map { YourPlanSum(burnKcal: burnKcal, days: $0.days) } }

    /// The week behind the sum, for the small bars.
    var shownDays: [DailyMacroTarget]? {
        stage == .saved ? saved?.plan.days : stage == .plan ? plan?.days : drafted?.days
    }

    private var proposedPlan: DietPlan? {
        guard let proposal, let plan else { return nil }
        return interactor.computeDietPlan(
            delegate: DietPlanDelegate(plan: plan),
            goal: goal,
            expenditureKcal: proposal.expenditureKcal,
            targetKcal: proposal.proposedTargetKcal
        )
    }

    /// The target it would take the place of, when that is another figure.
    var eatBeforeKcal: Int? {
        let before = stage == .saved ? saved?.planBefore : plan
        guard stage == .changed || stage == .proposal || stage == .saved,
              let kcal = before?.days.average.map({ Int($0.calories.rounded()) }), kcal != sum?.eatKcal else { return nil }
        return kcal
    }

    // MARK: - Opening and leaving

    func onViewAppear() {
        if hasOpened {
            // Back from a page of its own, or from a weigh-in, which can move the figures.
            if !isChanged, saved == nil { load() }
            return
        }
        hasOpened = true
        interactor.trackScreenEvent(event: Event.onAppear(stage: stage))
        guard weightKg != nil else { return }
        if delegate.opensGoal {
            if delegate.needsGoal, goal == nil {
                choosesFirstGoal = true
                redraft()
            }
            onPartPressed(.goal)
        } else if delegate.opensSplit {
            onPartPressed(.split)
        }
    }

    func onPartPressed(_ part: YourPlanPart) {
        interactor.trackEvent(event: Event.partOpened(part))
        if saved != nil {
            saved = nil
            settle()
        }
        router.showYourPlanPart(part, presenter: self)
    }

    func onWeighInPressed() {
        router.showLogWeightView()
    }

    func onDonePressed() {
        router.dismissScreen()
    }

    // MARK: - The first weight

    /// Keeps the first weight as a weigh-in, and the plan can be worked out.
    func onFirstWeightPressed() async {
        guard !isSaving, let user = interactor.currentUser else { return }
        isSaving = true
        defer { isSaving = false }
        let kilograms = UnitConversion.convertWeightToKg(firstWeight, from: unit)
        do {
            try await interactor.saveBodyMeasurement(
                bodyMeasurement: BodyMeasurementEntry(authorId: user.userId, weightKg: kilograms, date: now())
            )
            try await interactor.updateWeight(userId: user.userId, weight: kilograms, weightUnitPreference: unit)
        } catch {
            fail(error, title: String(localized: "Unable to Save Weight"))
            return
        }
        interactor.trackEvent(event: Event.firstWeight)
        interactor.playHaptic(option: .success)
        load()
        if weightKg == nil {
            weightKg = kilograms
            settle()
        }
    }

    func fail(_ error: Error, title: String) {
        interactor.trackEvent(event: Event.saveFail(error: error))
        interactor.playHaptic(option: .error)
        router.showAlert(title: title, error: error)
    }

    // MARK: - Events

    enum Event: LoggableEvent {
        case onAppear(stage: Stage)
        case partOpened(YourPlanPart)
        case firstWeight
        case saved(goalChanged: Bool, isFirst: Bool)
        case startedToday
        case undone
        case proposalKept
        case breakTaken(weeks: Int)
        case biggerDay
        case spellEnded
        case ownNumbers
        case ownLetGo
        case saveFail(error: Error)

        var eventName: String {
            switch self {
            case .onAppear: return "YourPlanView_Appear"
            case .partOpened: return "YourPlanView_Part_Opened"
            case .firstWeight: return "YourPlanView_FirstWeight_Saved"
            case .saved: return "YourPlanView_Save_Success"
            case .startedToday: return "YourPlanView_StartToday_Pressed"
            case .undone: return "YourPlanView_Undo_Pressed"
            case .proposalKept: return "YourPlanView_Proposal_Kept"
            case .breakTaken: return "YourPlanView_Break_Taken"
            case .biggerDay: return "YourPlanView_BiggerDay_Saved"
            case .spellEnded: return "YourPlanView_Spell_Ended"
            case .ownNumbers: return "YourPlanView_OwnNumbers_Saved"
            case .ownLetGo: return "YourPlanView_OwnNumbers_LetGo"
            case .saveFail: return "YourPlanView_Save_Fail"
            }
        }

        var parameters: [String: Any]? {
            switch self {
            case .onAppear(let stage): return ["stage": String(describing: stage)]
            case .partOpened(let part): return ["part": part.rawValue]
            case .saved(let goalChanged, let isFirst): return ["goal_changed": goalChanged, "is_first": isFirst]
            case .saveFail(let error): return error.eventParameters
            case .breakTaken(let weeks): return ["weeks": weeks]
            case .firstWeight, .startedToday, .undone, .proposalKept, .biggerDay, .spellEnded, .ownNumbers, .ownLetGo: return nil
            }
        }

        var type: LogType {
            if case .saveFail = self { return .severe }
            return .analytic
        }
    }
}
