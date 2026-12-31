//
//  AnalyticsPresenter.swift
//  Compound
//
//  Created by Andrew Coyle on 26/10/2025.
//

import SwiftUI

/// The Progress tab: what changed over the time picked, the goal's figure first.
@Observable
@MainActor
class AnalyticsPresenter {
    private let interactor: AnalyticsInteractor
    private let router: AnalyticsRouter
    private let defaults: UserDefaults
    private let calendar = Calendar.current

    var range: ProgressRange {
        didSet {
            // Not when it only follows what a metric's screen picked.
            guard range != .stored(in: defaults) else { return }
            range.store(in: defaults)
            interactor.trackEvent(event: Event.rangePicked(range))
        }
    }

    init(interactor: AnalyticsInteractor, router: AnalyticsRouter, defaults: UserDefaults = .standard) {
        self.interactor = interactor
        self.router = router
        self.defaults = defaults
        range = .stored(in: defaults)
    }

    // MARK: - What it shows

    @ObservationIgnored private let remembered = Remembered<ProgressTab>()

    /// It goes through every log, so it is kept until one of them changes.
    var tab: ProgressTab {
        remembered.value(on: Date(), for: range) {
            let settings = interactor.analyticsSettings
            let reader = interactor.progressReader(range: range, calendar: calendar)
            return ProgressTab(reader: reader, goal: goal, isGoalReached: isGoalReached) { settings.hides($0) }
        }
    }

    /// Only the goal that is running: a finished one has nothing left to say here.
    var goal: WeightGoal? {
        interactor.currentGoal.flatMap { $0.status == .active ? $0 : nil }
    }

    var figures: ProgressFigures { interactor.progressFigures }

    var isWeightHidden: Bool { interactor.analyticsSettings.isWeightHidden }

    /// Seen for now, until the screen is left.
    private(set) var isPeeking = false

    var isOffline: Bool { interactor.isOffline }

    var userImageUrl: String? { interactor.userImageUrl }

    var breakSince: Date? { interactor.openLoggingBreak?.startDate }

    func goalText(_ goal: WeightGoal) -> String {
        "\(figures.figure(goal.targetWeightKg, .bodyWeight)) \(figures.label(.bodyWeight))"
    }

    /// "about February 1"
    func goalDateText(_ goal: WeightGoal, trendKg: Double) -> String? {
        ProgressTab.goalDate(goal, trendKg: trendKg, now: Date(), calendar: calendar).map { date in
            String(localized: "about \(date.formatted(.dateTime.month(.wide).day()))")
        }
    }

    /// "after 9 months"
    func timeTaken(_ goal: WeightGoal, until date: Date) -> String {
        let months = calendar.dateComponents([.month], from: goal.createdAt, to: date).month ?? 0
        if months > 0 { return String(localized: "after \(months) months") }
        let weeks = max(1, (calendar.dateComponents([.day], from: goal.createdAt, to: date).day ?? 0) / 7)
        return String(localized: "after \(weeks) weeks")
    }

    // MARK: - Actions

    func onViewAppear(delegate: AnalyticsDelegate) {
        range = .stored(in: defaults)
        interactor.trackScreenEvent(event: Event.onAppear(delegate: delegate))
    }

    func onViewDisappear(delegate: AnalyticsDelegate) {
        isPeeking = false
        interactor.trackEvent(event: Event.onDisappear(delegate: delegate))
    }

    func onFirstTask() async {
        await interactor.syncStepsFromHealthKit(fromScratch: false)
    }

    func onMetricPressed(_ metric: ProgressMetric, from namespace: Namespace.ID? = nil) {
        interactor.trackEvent(event: Event.metricPressed(metric))
        router.showProgressMetricView(delegate: ProgressMetricDelegate(metric: metric, namespace: namespace))
    }

    func onEverythingPressed() {
        router.showProgressLibraryView()
    }

    func onPeekPressed() {
        isPeeking.toggle()
    }

    func onHideWeightPressed() {
        var settings = interactor.analyticsSettings
        settings.isWeightHidden.toggle()
        isPeeking = false
        interactor.trackEvent(event: Event.weightHidden(settings.isWeightHidden))
        Task {
            do {
                try await interactor.saveAnalyticsSettings(settings)
            } catch {
                interactor.trackEvent(event: Event.saveFail(error: error))
                router.showAlert(error: error)
            }
        }
    }

    func onWeighInPressed() {
        interactor.playHaptic(option: .selection)
        router.showLogWeightView()
    }

    func onMeasurePressed() {
        router.showMeasureView(delegate: MeasureDelegate())
    }

    func onPhotosPressed() {
        router.showProgressPhotosView()
    }

    func onPickGoalPressed() {
        router.showGoalReachedView()
    }

    func onDriftPressed() {
        router.showYourPlanView(delegate: YourPlanDelegate(opensGoal: true))
    }

    private var isGoalReached: Bool { goal?.isReached(weighIns: interactor.bodyMeasurements) ?? false }

    /// "1.2 kg above the 81 kg you're holding"
    func driftText(_ driftKg: Double) -> String? {
        guard let goal else { return nil }
        let amount = "\(figures.figure(abs(driftKg), .bodyWeight)) \(figures.label(.bodyWeight))"
        return driftKg > 0
            ? String(localized: "\(amount) above the \(goalText(goal)) you're holding")
            : String(localized: "\(amount) below the \(goalText(goal)) you're holding")
    }

    /// The screen where the calorie target is looked at and changed.
    func onLookAtTargetPressed() {
        router.showSettingPageView(delegate: SettingPageDelegate(page: .week))
    }

    func onStartLoggingAgainPressed() {
        Task {
            do {
                try await interactor.endLoggingBreak()
            } catch {
                interactor.trackEvent(event: Event.saveFail(error: error))
                router.showAlert(error: error)
            }
        }
    }

    func onStarterPressed(_ starter: ProgressTab.Starter) {
        switch starter {
        case .weighIn: onWeighInPressed()
        case .train: onTrainPressed()
        case .food: onLogFoodPressed()
        case .measure: onMeasurePressed()
        case .photo: onPhotosPressed()
        case .health: router.showIntegrationsView(delegate: IntegrationsDelegate())
        }
    }

    /// The workout under way, or a new one with nothing in it.
    private func onTrainPressed() {
        guard interactor.activeSession == nil else {
            router.showWorkoutTrackerView()
            return
        }
        Task {
            do {
                try await interactor.startBlankWorkout()
                router.showWorkoutTrackerView()
            } catch {
                interactor.trackEvent(event: Event.startWorkoutFail(error: error))
                router.showSimpleAlert(title: String(localized: "Could Not Start Workout"), subtitle: String(localized: "Please try again."))
            }
        }
    }

    /// The meal being put together, or a new one.
    private func onLogFoodPressed() {
        guard let userId = interactor.currentUser?.userId else { return }
        let now = Date()
        let meal = interactor.draftMeal ?? MealLogModel(authorId: userId, dayKey: now.dayKey, date: now, items: [])
        router.showAddMealView(delegate: AddMealDelegate(mealLog: meal))
    }

    func onAskCoachPressed() {
        router.showCoach(context: CoachContext(kind: .weightTrend, title: String(localized: "Progress")))
    }

    func onProfilePressed(transitionId: String, namespace: Namespace.ID) {
        router.showProfileViewZoom(transitionId: transitionId, namespace: namespace)
    }

    func onWeeklyReviewPressed() {
        router.showYourWeeksView()
    }

    enum Event: LoggableEvent {
        case onAppear(delegate: AnalyticsDelegate)
        case onDisappear(delegate: AnalyticsDelegate)
        case rangePicked(ProgressRange)
        case metricPressed(ProgressMetric)
        case weightHidden(Bool)
        case saveFail(error: Error)
        case startWorkoutFail(error: Error)

        var eventName: String {
            switch self {
            case .onAppear: return "AnalyticsView_Appear"
            case .onDisappear: return "AnalyticsView_Disappear"
            case .rangePicked: return "AnalyticsView_Range_Picked"
            case .metricPressed: return "AnalyticsView_Metric_Pressed"
            case .weightHidden: return "AnalyticsView_Weight_Hidden"
            case .saveFail: return "AnalyticsView_Save_Fail"
            case .startWorkoutFail: return "AnalyticsView_StartWorkout_Fail"
            }
        }

        var parameters: [String: Any]? {
            switch self {
            case .onAppear(delegate: let delegate), .onDisappear(delegate: let delegate): return delegate.eventParameters
            case .rangePicked(let range): return ["range": range.rawValue]
            case .metricPressed(let metric): return ["metric": metric.eventName]
            case .weightHidden(let isHidden): return ["is_hidden": isHidden]
            case .saveFail(let error), .startWorkoutFail(let error): return error.eventParameters
            }
        }

        var type: LogType {
            switch self {
            case .saveFail, .startWorkoutFail: return .warning
            default: return .analytic
            }
        }
    }
}
