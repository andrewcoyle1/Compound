//
//  EnergyBalancePresenter.swift
//  Compound
//
//  Created by Cursor on 07/02/2026.
//

import SwiftUI

/// Eaten and burned on a beam: a week, seven weeks or three months, or one of their days or weeks.
@Observable
@MainActor
class EnergyBalancePresenter {

    enum Span: String, CaseIterable, Hashable {
        case days, weeks, months

        var name: String {
            switch self {
            case .days: return String(localized: "7 Days")
            case .weeks: return String(localized: "7 Weeks")
            case .months: return String(localized: "3 Months")
            }
        }

        var bars: Int { self == .months ? 13 : 7 }
        var dayCount: Int { self == .days ? bars : bars * 7 }
    }

    private let interactor: EnergyBalanceInteractor
    private let router: EnergyBalanceRouter
    let calendar: Calendar
    private let now: Date

    private(set) var log: BalanceLog
    private(set) var estimate: ExpenditureEstimate
    private(set) var disagreement: ScaleDisagreement?
    private(set) var span = Span.days
    /// The first day of the bar that is read out.
    private(set) var picked: Date?
    /// The first of the seven days, where they are a week gone by.
    private(set) var weekStart: Date?

    init(interactor: EnergyBalanceInteractor, router: EnergyBalanceRouter, now: Date = Date(), calendar: Calendar = .current) {
        self.interactor = interactor
        self.router = router
        self.now = now
        self.calendar = calendar
        log = BalanceLog(food: interactor.foodDays, plan: interactor.currentDietPlan, now: now, calendar: calendar)
        estimate = interactor.currentExpenditure
        loadData()
    }

    /// Whatever was logged from here, or on another device.
    func loadData() {
        log = BalanceLog(food: interactor.foodDays, plan: interactor.currentDietPlan, now: now, calendar: calendar)
        estimate = interactor.currentExpenditure
        disagreement = isLearning
            ? nil
            : ScaleDisagreement(log: log, history: interactor.expenditureHistory, kcalPerKg: interactor.expenditureKcalPerKg)
    }

    // MARK: - The days

    /// Every day on the screen, oldest first.
    var days: [Date] {
        if span == .days, let weekStart { return log.days(from: weekStart, count: Span.days.dayCount) }
        return log.lastDays(span.dayCount)
    }

    /// A bar's days.
    var bars: [[Date]] {
        let days = days
        guard span != .days else { return days.map { [$0] } }
        return stride(from: 0, to: days.count, by: 7).map { Array(days[$0..<min($0 + 7, days.count)]) }
    }

    var pickedDays: [Date]? { picked.flatMap { picked in bars.first { $0.first == picked } } }

    /// A bar says nothing from fewer days than it needs.
    func stretch(ofBar days: [Date]) -> BalanceStretch? {
        guard let stretch = log.stretch(days), days.count == 1 || stretch.counted >= BalanceLog.enough else { return nil }
        return stretch
    }

    var fullDays: Int { log.stretch(days)?.counted ?? 0 }

    /// The whole of it, or nil while there are too few full days. Where a new goal began in it, only since then.
    var whole: BalanceStretch? { stretch(ofBar: split?.after ?? days) }

    /// The days before and after a goal that began in here, when each side has enough to say.
    var split: (before: [Date], after: [Date])? {
        guard span != .days, let goal else { return nil }
        let begun = calendar.startOfDay(for: goal.createdAt)
        let sides = (before: days.filter { $0 < begun }, after: days.filter { $0 >= begun })
        guard stretch(ofBar: sides.before) != nil, sides.before.count > 1, sides.after.count > 1, stretch(ofBar: sides.after) != nil else { return nil }
        return sides
    }

    /// What the beam shows.
    var shown: BalanceStretch? {
        guard let pickedDays else { return whole }
        return stretch(ofBar: pickedDays)
    }

    var isOneDay: Bool { pickedDays?.count == 1 }

    var breakDays: Int { days.count(where: log.food.isInBreak) }

    var isTodayWaiting: Bool {
        guard span == .days, weekStart == nil else { return false }
        return log.food.loggedDays.contains(log.today)
    }

    // MARK: - What it stands against

    /// Still the formula, until there are weigh-ins and full days enough to measure it.
    var isLearning: Bool { estimate.isProvisional }

    /// What the burn may be off by either way.
    var giveOrTake: Double? { estimate.likelyRange.map { ($0.upperBound - $0.lowerBound) / 2 } }

    func isAboutEven(_ stretch: BalanceStretch) -> Bool {
        guard let giveOrTake else { return abs(stretch.gap.rounded()) < 1 }
        return abs(stretch.gap) <= giveOrTake
    }

    var goal: WeightGoal? { interactor.currentGoal.flatMap { $0.status == .active ? $0 : nil } }

    var isOnPlan: Bool {
        guard let whole, let planned = whole.planned else { return false }
        return abs(whole.gap - planned) <= giveOrTake ?? 0
    }

    /// The app's own floor for them, which no plan of its goes under.
    var floorKcal: Double { CalorieFloor.standard.minimumValue(for: interactor.currentUser?.submittedGender) }

    /// A week that averaged less than any plan would ask for.
    var isFarUnder: Bool {
        guard span == .days, picked == nil, let whole, whole.gap < 0 else { return false }
        return whole.eaten < floorKcal
    }

    var isWeightHidden: Bool { interactor.analyticsSettings.isWeightHidden }

    /// What the gap comes to on the scale, on paper.
    var weeklyKg: Double? {
        let kcalPerKg = interactor.expenditureKcalPerKg
        guard let whole, !isLearning, !isWeightHidden, !isAboutEven(whole), kcalPerKg > 0 else { return nil }
        return whole.gap * 7 / kcalPerKg
    }

    var weightUnit: WeightUnitPreference { interactor.currentUser?.submittedWeightUnitPreference ?? .kilograms }

    /// The day that kept the week off its plan.
    var tippingDay: Date? { giveOrTake.flatMap { log.dayThatTippedIt(days, giveOrTake: $0) } }

    // MARK: - Actions

    func onViewAppear() {
        loadData()
        interactor.trackScreenEvent(event: Event.onAppear)
    }

    func onViewDisappear() {
        interactor.trackEvent(event: Event.onDisappear)
    }

    func onSpanPicked(_ span: Span) {
        guard span != self.span || weekStart != nil else { return }
        self.span = span
        picked = nil
        weekStart = nil
        interactor.trackEvent(event: Event.spanPicked(span))
    }

    /// A second press lets go of it.
    func onBarPressed(_ first: Date) {
        picked = picked == first ? nil : first
        guard picked != nil else { return }
        interactor.trackEvent(event: Event.barPicked(span))
    }

    /// The picked week's own seven days.
    func onItsDaysPressed() {
        guard span != .days, let picked else { return }
        weekStart = picked
        self.picked = nil
        span = .days
    }

    func onThisWeekPressed() {
        weekStart = nil
        picked = nil
    }

    /// Whether anything can be said about the picked day.
    var canAskAboutPicked: Bool {
        guard isOneDay, let picked, !log.food.isInBreak(picked) else { return false }
        if case .full = log.food.day(picked) { return false }
        return true
    }

    func onAskPressed() {
        guard canAskAboutPicked, let picked else { return }
        router.showFoodDayView(day: picked)
    }

    var weighsIn: Bool {
        isLearning && !interactor.bodyMeasurements.contains {
            $0.deletedAt == nil && $0.weightKg != nil && calendar.isDate($0.date, inSameDayAs: now)
        }
    }

    func onActionPressed() {
        if weighsIn { router.showLogWeightView() } else { onAddMealPressed() }
    }

    /// A meal already begun is offered rather than thrown away.
    func onAddMealPressed() {
        guard let userId = interactor.currentUser?.userId else { return }
        let new = MealLogModel(authorId: userId, dayKey: now.dayKey, date: now, items: [])
        router.showAddMealView(delegate: AddMealDelegate(mealLog: interactor.draftMeal ?? new))
    }

    func onYourPlanPressed() {
        router.showYourPlanView(delegate: YourPlanDelegate())
    }

    func onGoalPressed() {
        router.showYourPlanView(delegate: YourPlanDelegate(opensGoal: true))
    }

    func onAgainstPlanPressed() {
        router.showBalancePlanView(presenter: self)
    }

    func onDisagreementPressed() {
        router.showBalanceScaleView(presenter: self)
    }

    /// From the page about the scale, back to the weeks behind it.
    func onWeeksPressed() {
        onSpanPicked(.weeks)
        router.dismissLastScreen()
    }

    func onDonePressed() {
        router.dismissLastScreen()
    }

    func onAskCoachPressed() {
        router.showCoach(context: CoachContext(kind: .expenditure, title: String(localized: "Energy Balance")))
    }
}

extension EnergyBalancePresenter {
    enum Event: LoggableEvent {
        case onAppear
        case onDisappear
        case spanPicked(Span)
        case barPicked(Span)

        var eventName: String {
            switch self {
            case .onAppear: return "EnergyBalanceView_Appear"
            case .onDisappear: return "EnergyBalanceView_Disappear"
            case .spanPicked: return "EnergyBalanceView_Span_Picked"
            case .barPicked: return "EnergyBalanceView_Bar_Picked"
            }
        }

        var parameters: [String: Any]? {
            switch self {
            case .spanPicked(let span), .barPicked(let span): return ["span": span.rawValue]
            case .onAppear, .onDisappear: return nil
            }
        }

        var type: LogType { .analytic }
    }
}
