//
//  GoalProgressPresenter.swift
//  Compound
//

import SwiftUI

@Observable
@MainActor
class GoalProgressPresenter {

    private let interactor: GoalProgressInteractor
    private let router: GoalProgressRouter

    var activeGoal: WeightGoal? {
        interactor.currentGoal
    }

    /// The user's own unit. Goals and weigh-ins are stored in kilograms.
    var weightUnit: WeightUnitPreference {
        interactor.currentUser?.submittedWeightUnitPreference ?? .kilograms
    }

    init(interactor: GoalProgressInteractor, router: GoalProgressRouter) {
        self.interactor = interactor
        self.router = router
    }

    func onDismissPressed() {
        router.dismissScreen()
    }

    func onAddWeightPressed() {
        router.showLogWeightView()
    }

    /// Weigh-ins since the goal was set. Read live, so a goal set from this screen's empty state,
    /// or a weigh-in imported while it is open, shows straight away.
    private var weightEntriesSinceGoal: [BodyMeasurementEntry] {
        guard let goal = activeGoal else { return [] }
        return interactor.bodyMeasurements
            .filter { $0.deletedAt == nil && $0.weightKg != nil && $0.date >= goal.createdAt }
            .sorted { $0.date < $1.date }
    }

    /// Every weigh-in's trend weight, smoothed over the whole history so the first ones after the
    /// goal was set are not a fresh start (`GoalTimeline.trend`).
    private var trendSinceGoal: [(entry: BodyMeasurementEntry, trendKg: Double)] {
        guard let goal = activeGoal else { return [] }
        return GoalTimeline.trend(of: interactor.bodyMeasurements).filter { $0.entry.date >= goal.createdAt }
    }

    /// The trend weight now, not the last weigh-in: progress should not jump with a day of water.
    var currentWeightKg: Double? {
        guard !weightEntriesSinceGoal.isEmpty else { return nil }
        return GoalTimeline.latestTrendWeightKg(of: interactor.bodyMeasurements)
    }

    func onSetGoalPressed() {
        router.showYourPlanView(delegate: YourPlanDelegate(opensGoal: true))
    }

    func onChangeGoalPressed() {
        router.showYourPlanView(delegate: YourPlanDelegate(opensGoal: true))
    }
}

extension GoalProgressPresenter: @MainActor MetricDetailPresenter {

    func onViewAppear() {
        interactor.trackScreenEvent(event: Event.onAppear)
    }

    func onViewDisappear() {
        interactor.trackEvent(event: Event.onDisappear)
    }

    func onAppear() async { }

    typealias Entry = GoalProgressEntry

    /// Each weigh-in as logged, with the progress its trend weight stood at.
    var entries: [GoalProgressEntry] {
        guard let goal = activeGoal else { return [] }
        return trendSinceGoal.compactMap { point in
            guard let weightKg = point.entry.weightKg else { return nil }
            return GoalProgressEntry(
                id: point.entry.id,
                date: point.entry.date,
                weightKg: weightKg,
                progressPercent: goal.calculateProgress(currentWeight: point.trendKg) * 100,
                weightUnit: weightUnit
            )
        }
    }

    var timeSeries: [TimeSeries] {
        guard activeGoal != nil else { return [] }
        return [TimeSeries(name: String(localized: "Progress"), data: entries.map { TimeSeriesDatapoint(id: $0.id, date: $0.date, value: $0.progressPercent) })]
    }

    var customChartView: AnyView? {
        guard let goal = activeGoal else {
            return AnyView(
                EmptyPlate(
                    title: String(localized: "No Active Weight Goal"),
                    detail: String(localized: "Set a weight goal to track your progress toward your target."),
                    actionTitle: String(localized: "Set Goal")
                ) { self.onSetGoalPressed() }
            )
        }

        let progress = currentWeightKg.map { goal.calculateProgress(currentWeight: $0) } ?? 0
        let progressPercent = progress * 100

        return AnyView(
            VStack(alignment: .leading, spacing: Spacing.xl) {
                VStack(alignment: .leading, spacing: Spacing.xs) {
                    Text(goal.objective.description)
                        .plateFont(.detail)
                        .foregroundStyle(.inkSecondary)
                    Text(Format.percent(progress))
                        .plateFont(.hero)
                }
                .frame(maxWidth: .infinity, alignment: .leading)

                MacroProgressChart(
                    current: progressPercent,
                    target: 100,
                    maxValue: 100,
                    color: Color.Metric.goalProgress,
                    unit: "%"
                )
                .frame(height: ControlSize.icon)

                HStack {
                    weightLabel(String(localized: "goalProgress.start", defaultValue: "Start"), goal.startingWeightKg)
                    Spacer()
                    if let current = currentWeightKg {
                        weightLabel(String(localized: "Trend"), current)
                        Spacer()
                    }
                    weightLabel(String(localized: "Target"), goal.targetWeightKg)
                }
                .plateFont(.note)
                .foregroundStyle(.inkSecondary)
            }
            .padding()
        )
    }

    /// A stored kilogram weight in the user's unit, as the entries show it.
    func weightText(_ kilos: Double) -> String {
        Format.weight(kg: kilos, unit: weightUnit)
    }

    private func weightLabel(_ title: String, _ kilos: Double) -> some View {
        VStack(alignment: .leading, spacing: Spacing.xxs) {
            Text(verbatim: title)
            Text(weightText(kilos))
                .plateFont(.figureMini)
                .foregroundStyle(.inkPrimary)
        }
    }

    var configuration: MetricConfiguration {
        MetricConfiguration(
            title: String(localized: "Goal Progress"),
            analyticsName: "GoalProgressView",
            yAxisSuffix: "%",
            seriesNames: [String(localized: "Progress")],
            showsAddButton: activeGoal != nil,
            sectionHeader: "Weight History",
            emptyStateMessage: activeGoal == nil
                ? String(localized: "Set a weight goal to track your progress.")
                : String(localized: "Log your weight to track progress toward your target."),
            chartColor: Color.Metric.goalProgress
        )
    }

    func onAddPressed() {
        onAddWeightPressed()
    }

}

extension GoalProgressPresenter {
    enum Event: LoggableEvent {
        case onAppear
        case onDisappear

        var eventName: String {
            switch self {
            case .onAppear: return "GoalProgressView_Appear"
            case .onDisappear: return "GoalProgressView_Disappear"
            }
        }

        var parameters: [String: Any]? { nil }

        var type: LogType { .analytic }
    }
}
