//
//  GoalReachedPresenter.swift
//  Compound
//

import Foundation

/// The weight goal is reached: hold it, or go on down or up. Nothing about the food changes until one is
/// picked and set, and then from tomorrow. What a pick comes to, saving it and undoing it are Your Plan's.
@Observable
@MainActor
final class GoalReachedPresenter {
    private let interactor: GoalReachedInteractor
    private let router: YourPlanRouter
    private let calendar: Calendar
    let plan: YourPlanPresenter

    /// The goal as it was when the screen opened. Setting the next one puts it away.
    let goal: WeightGoal?
    let reachedOn: Date?
    let points: [TrendPoint]
    private(set) var picked: OverarchingObjective = .maintain

    init(
        interactor: GoalReachedInteractor,
        router: YourPlanRouter,
        calendar: Calendar = .current,
        now: @escaping () -> Date = { Date() }
    ) {
        self.interactor = interactor
        self.router = router
        self.calendar = calendar
        plan = YourPlanPresenter(interactor: interactor, router: router, delegate: YourPlanDelegate(), calendar: calendar, now: now)
        let goal = interactor.currentGoal.flatMap { $0.status == .active && !$0.isMaintaining ? $0 : nil }
        self.goal = goal
        reachedOn = goal?.reachedOn(weighIns: interactor.bodyMeasurements, calendar: calendar)
        let start = goal.map { calendar.startOfDay(for: $0.createdAt) } ?? .distantFuture
        points = GoalTimeline.trend(of: interactor.bodyMeasurements)
            .filter { $0.entry.date >= start }
            .map { TrendPoint(date: $0.entry.date, value: $0.trendKg) }
        pick(.maintain)
    }

    // MARK: - What was done

    private var unit: WeightUnitPreference { plan.unit }

    var isWeightHidden: Bool { plan.isWeightHidden }

    func text(_ kilograms: Double) -> String { Format.weight(kg: kilograms, unit: unit) }

    /// "81", for the big place.
    var figure: String {
        UnitConversion.convertWeight(goal?.targetWeightKg ?? 0, to: unit).formatted(.number.precision(.fractionLength(0...1)))
    }

    var unitLabel: String { unit == .pounds ? "lb" : "kg" }

    var subtitle: String {
        reachedOn.map { String(localized: "reached on \($0.formatted(.dateTime.month(.abbreviated).day()))") } ?? ""
    }

    /// "9 months, and 11 kg lighter"
    var summary: String {
        guard let goal else { return "" }
        let time = length(from: goal.createdAt, to: reachedOn ?? goal.createdAt)
        guard !isWeightHidden else { return time }
        let amount = text(abs(goal.startingWeightKg - goal.targetWeightKg))
        return goal.isLosing
            ? String(localized: "\(time), and \(amount) lighter")
            : String(localized: "\(time), and \(amount) heavier")
    }

    private func length(from start: Date, to end: Date) -> String {
        let months = calendar.dateComponents([.month], from: start, to: end).month ?? 0
        if months > 0 { return String(localized: "\(months) months") }
        let weeks = max(1, (calendar.dateComponents([.day], from: start, to: end).day ?? 0) / 7)
        return String(localized: "\(weeks) weeks")
    }

    // MARK: - What can come next

    /// Holding first. Losing isn't offered to somebody near underweight.
    var choices: [OverarchingObjective] {
        plan.limits.canLose ? [.maintain, .loseWeight, .gainWeight] : [.maintain, .gainWeight]
    }

    func title(of choice: OverarchingObjective) -> String {
        switch choice {
        case .maintain: return String(localized: "Hold here")
        case .loseWeight: return goal?.isLosing == true ? String(localized: "Go a bit lower") : String(localized: "Lose a little")
        case .gainWeight: return goal?.isGaining == true ? String(localized: "Keep building") : String(localized: "Build some muscle")
        }
    }

    func detail(of choice: OverarchingObjective) -> String {
        if choice == .maintain {
            guard let band, !isWeightHidden else { return String(localized: "stay where you are") }
            return String(localized: "stay between \(text(band.lowerBound)) and \(text(band.upperBound))")
        }
        let isPicked = picked == choice
        let targetKg = isPicked ? plan.draft.targetKg : plan.limits.defaultTargetKg(choice)
        let rateKg = isPicked ? plan.draft.rateKg : plan.limits.defaultRateKg(choice)
        let weeks = GoalTimeline.weeks(distanceKg: targetKg - (plan.weightKg ?? targetKg), weeklyRateKg: rateKg)
        let time = String(localized: "about \(String(localized: "\(weeks) weeks"))")
        return isWeightHidden ? time : "\(text(targetKg)), \(time)"
    }

    func symbol(of choice: OverarchingObjective) -> String {
        switch choice {
        case .maintain: return Symbol.hold
        case .loseWeight: return Symbol.goLower
        case .gainWeight: return Symbol.goHigher
        }
    }

    /// The range that counts as holding the weight reached.
    var band: ClosedRange<Double>? {
        goal.map { ($0.targetWeightKg - $0.bandKg)...($0.targetWeightKg + $0.bandKg) }
    }

    func onChoicePressed(_ choice: OverarchingObjective) {
        guard choice != picked else { return }
        pick(choice)
    }

    /// Holding is at the weight reached, not at today's. The others start from the usual distance and pace.
    private func pick(_ choice: OverarchingObjective) {
        guard let goal else { return }
        picked = choice
        let limits = plan.limits
        plan.change { draft in
            draft.objective = choice
            draft.targetKg = choice == .maintain ? goal.targetWeightKg : limits.defaultTargetKg(choice)
            draft.rateKg = limits.defaultRateKg(choice)
            draft.startsFresh = true
        }
    }

    /// How far and how fast, on Your Plan's own page for the goal.
    func onChangePressed() {
        plan.onPartPressed(.goal)
    }

    /// The goal's page can turn it into another kind of goal.
    func onViewAppear() {
        interactor.trackScreenEvent(event: Event.onAppear)
        if plan.saved == nil, goal != nil { picked = plan.draft.objective }
    }

    // MARK: - Eating

    var eatKcal: Int? { plan.saved == nil ? plan.draftSum?.eatKcal : plan.sum?.eatKcal }

    /// "440 more than now"
    var eatChange: String? {
        guard let eatKcal, let before = plan.saved.map({ $0.planBefore }) ?? plan.plan,
              let now = before.days.average.map({ Int($0.calories.rounded()) }) else { return nil }
        if eatKcal == now { return String(localized: "the same as now") }
        return eatKcal > now
            ? String(localized: "\((eatKcal - now).formatted()) more than now")
            : String(localized: "\((now - eatKcal).formatted()) less than now")
    }

    // MARK: - Setting it

    var setTitle: String {
        if picked == .maintain {
            return isWeightHidden || goal == nil ? String(localized: "Hold Here") : String(localized: "Hold at \(text(goal?.targetWeightKg ?? 0))")
        }
        return isWeightHidden ? String(localized: "Set This Goal") : String(localized: "Go for \(text(plan.draft.targetKg))")
    }

    func onSetPressed() async {
        interactor.trackEvent(event: Event.set(picked))
        await plan.onSavePressed()
    }

    var canUndo: Bool { plan.saved?.planBefore != nil }

    /// Back to the reached goal, with the same one picked.
    func onUndoPressed() async {
        await plan.onUndoPressed()
        if plan.saved == nil { pick(picked) }
    }

    func onDonePressed() {
        router.dismissScreen()
    }

    // MARK: - Events

    enum Event: LoggableEvent {
        case onAppear
        case set(OverarchingObjective)

        var eventName: String {
            switch self {
            case .onAppear: return "GoalReachedView_Appear"
            case .set: return "GoalReachedView_Set_Pressed"
            }
        }

        var parameters: [String: Any]? {
            if case .set(let objective) = self { return ["objective": String(describing: objective)] }
            return nil
        }

        var type: LogType { .analytic }
    }
}
