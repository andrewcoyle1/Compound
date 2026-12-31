//
//  NutritionMetricDetailPresenter.swift
//  Compound
//
//  Created by Cursor on 06/02/2026.
//

import SwiftUI

struct NutritionMetricDetailDelegate {}

@Observable
@MainActor
final class NutritionMetricDetailPresenter: @MainActor MetricDetailPresenter {
    typealias Entry = NutritionMetricEntry

    let interactor: NutritionAnalyticsInteractor
    private let router: NutritionAnalyticsRouter
    let metric: NutritionMetric
    private let calendar = Calendar.current

    private(set) var entries: [NutritionMetricEntry] = []

    // What the page reads, by the start of each day.
    private(set) var totals: [Date: DailyMacroTarget] = [:]
    private(set) var amounts: [Date: Double] = [:]
    /// What the plan asks of each weekday, as the calendar numbers them.
    private(set) var targets: [Int: Double] = [:]
    private(set) var hasLoaded = false

    var range = DayRange.week {
        didSet {
            guard range != oldValue else { return }
            interactor.trackEvent(event: Event.rangePicked(metric: metric, range: range))
        }
    }

    /// Nutrition metrics use a bar or stacked bar chart, not the contribution chart.
    var contributionSeries: TimeSeries? { nil }

    var timeSeries: [TimeSeries] {
        if metric == .macros {
            let proteinData = entries.compactMap { entry -> TimeSeriesDatapoint? in
                guard let protein = entry.proteinGrams else { return nil }
                return TimeSeriesDatapoint(id: "\(entry.id)-p", date: entry.date, value: protein)
            }
            let carbsData = entries.compactMap { entry -> TimeSeriesDatapoint? in
                guard let carbs = entry.carbGrams else { return nil }
                return TimeSeriesDatapoint(id: "\(entry.id)-c", date: entry.date, value: carbs)
            }
            let fatData = entries.compactMap { entry -> TimeSeriesDatapoint? in
                guard let fats = entry.fatGrams else { return nil }
                return TimeSeriesDatapoint(id: "\(entry.id)-f", date: entry.date, value: fats)
            }
            return [
                TimeSeries(name: String(localized: "Protein"), data: proteinData),
                TimeSeries(name: String(localized: "Carbs"), data: carbsData),
                TimeSeries(name: String(localized: "Fat"), data: fatData)
            ]
        }
        let data = entries.map { TimeSeriesDatapoint(id: $0.id, date: $0.date, value: $0.value) }
        return [TimeSeries(name: metric.title, data: data)]
    }

    var configuration: MetricConfiguration {
        if metric == .macros {
            return MetricConfiguration(
                title: metric.title,
                analyticsName: "NutritionMetricDetail_Macros",
                yAxisSuffix: "",
                seriesNames: [String(localized: "Protein"), String(localized: "Carbs"), String(localized: "Fat")],
                showsAddButton: true,
                sectionHeader: "Daily Values",
                emptyStateMessage: String(localized: "No macro data. Log meals to see your nutrition over time."),
                chartColor: nil,
                chartType: .stackedBar,
                isMacrosChart: true,
                macrosYAxisSuffix: " g",
                addActionTitle: String(localized: "Log Meal"),
                addActionSystemImage: "plus"
            )
        }
        return MetricConfiguration(
            title: metric.title,
            analyticsName: "NutritionMetricDetail_\(metric.title.replacingOccurrences(of: " ", with: ""))",
            yAxisSuffix: metric.yAxisSuffix,
            seriesNames: [metric.title],
            showsAddButton: true,
            sectionHeader: "Daily Values",
            emptyStateMessage: String(localized: "No \(metric.title.lowercased()) data. Log meals to see your nutrition over time."),
            chartColor: metric.chartColor,
            chartType: .bar,
            addActionTitle: String(localized: "Log Meal"),
            addActionSystemImage: "plus"
        )
    }

    init(interactor: NutritionAnalyticsInteractor, router: NutritionAnalyticsRouter, metric: NutritionMetric) {
        self.interactor = interactor
        self.router = router
        self.metric = metric
    }

    func onViewAppear() {
        interactor.trackScreenEvent(event: Event.onAppear(metric: metric))
    }

    func onViewDisappear() {
        interactor.trackEvent(event: Event.onDisappear(metric: metric))
    }

    func onAppear() async {
        let endDate = Date()
        guard let startDate = calendar.date(byAdding: .year, value: -1, to: endDate) else { return }
        let startDayKey = calendar.startOfDay(for: startDate).dayKey
        let endDayKey = calendar.startOfDay(for: endDate).dayKey

        await loadPage(startDayKey: startDayKey, endDayKey: endDayKey)

        var newEntries: [NutritionMetricEntry] = []

        if metric == .macros {
            // Local reads for a chart; no data draws an empty chart, so a failure is logged but not shown.
            for item in loadDailyTotals(startDayKey: startDayKey, endDayKey: endDayKey) {
                guard let date = Date(dayKey: item.dayKey) else { continue }
                let totals = item.totals
                let total = totals.proteinGrams + totals.carbGrams + totals.fatGrams
                guard total > 0 else { continue }
                newEntries.append(NutritionMetricEntry(
                    date: date,
                    value: totals.calories,
                    metric: metric,
                    proteinGrams: totals.proteinGrams,
                    carbGrams: totals.carbGrams,
                    fatGrams: totals.fatGrams
                ))
            }
        } else if metric.usesTotals {
            for item in loadDailyTotals(startDayKey: startDayKey, endDayKey: endDayKey) {
                guard let date = Date(dayKey: item.dayKey),
                      let value = metric.extractValue(totals: item.totals, breakdown: nil),
                      value > 0 else { continue }
                newEntries.append(NutritionMetricEntry(date: date, value: value, metric: metric))
            }
        } else {
            for item in loadDailyBreakdown(startDayKey: startDayKey, endDayKey: endDayKey) {
                guard let date = Date(dayKey: item.dayKey),
                      let value = metric.extractValue(totals: nil, breakdown: item.breakdown),
                      value > 0 else { continue }
                newEntries.append(NutritionMetricEntry(date: date, value: value, metric: metric))
            }
        }

        entries = newEntries.sorted { $0.date < $1.date }
    }

    /// Two years, so that a year has one to stand beside. Every logged day, with a mark or without.
    private func loadPage(startDayKey: String, endDayKey: String) async {
        let earliest = Date(dayKey: startDayKey).flatMap { calendar.date(byAdding: .year, value: -1, to: $0) }?.dayKey ?? startDayKey
        func byDay<Value>(_ items: [(dayKey: String, value: Value)]) -> [Date: Value] {
            Dictionary(
                items.compactMap { item in Date(dayKey: item.dayKey).map { (calendar.startOfDay(for: $0), item.value) } },
                uniquingKeysWith: { _, later in later }
            )
        }
        if metric.usesTotals {
            totals = byDay(loadDailyTotals(startDayKey: earliest, endDayKey: endDayKey).map { ($0.dayKey, $0.totals) })
                .filter { $0.value.calories > 0 }
            amounts = totals.compactMapValues { metric.extractValue(totals: $0, breakdown: nil) }
            await loadTargets()
        } else {
            amounts = byDay(loadDailyBreakdown(startDayKey: earliest, endDayKey: endDayKey).map { ($0.dayKey, $0.breakdown) })
                .compactMapValues { metric.extractValue(totals: nil, breakdown: $0) }
                .filter { $0.value > 0 }
        }
        hasLoaded = true
    }

    /// The plan is only what the figure is set beside, so a day it can't be read for is left without one.
    private func loadTargets() async {
        guard let userId = interactor.userId else { return }
        let today = calendar.startOfDay(for: Date())
        for daysAgo in 1...DayRange.week.days {
            guard let day = calendar.date(byAdding: .day, value: -daysAgo, to: today),
                  let target = try? await interactor.getDailyTarget(for: day, userId: userId) else { continue }
            targets[calendar.component(.weekday, from: day)] = metric.extractValue(totals: target, breakdown: nil)
        }
    }

    private func loadDailyTotals(startDayKey: String, endDayKey: String) -> [(dayKey: String, totals: DailyMacroTarget)] {
        do {
            return try interactor.getDailyTotals(startDayKey: startDayKey, endDayKey: endDayKey)
        } catch {
            interactor.trackEvent(event: Event.loadFail(metric: metric, error: error))
            return []
        }
    }

    private func loadDailyBreakdown(startDayKey: String, endDayKey: String) -> [(dayKey: String, breakdown: DailyNutritionBreakdown)] {
        do {
            return try interactor.getDailyNutritionBreakdown(startDayKey: startDayKey, endDayKey: endDayKey)
        } catch {
            interactor.trackEvent(event: Event.loadFail(metric: metric, error: error))
            return []
        }
    }

    /// These values are derived from logged meals, so the action is to log one. Mirrors
    /// `SearchPresenter.onLogMealPressed`: an existing draft is offered rather than silently
    /// replaced.
    func onAddPressed() {
        guard let userId = interactor.userId else { return }
        if let draft = interactor.draftMeal {
            router.showAddMealView(delegate: AddMealDelegate(mealLog: draft))
            return
        }
        router.showAddMealView(
            delegate: AddMealDelegate(
                mealLog: MealLogModel(
                    authorId: userId,
                    dayKey: Date().dayKey,
                    date: Date(),
                    items: []
                )
            )
        )
    }

    func onDismissPressed() {
        router.dismissScreen()
    }

}

extension NutritionMetricDetailPresenter {
    /// One set of names for every metric, told apart by the `metric` parameter.
    enum Event: LoggableEvent {
        case onAppear(metric: NutritionMetric)
        case onDisappear(metric: NutritionMetric)
        case loadFail(metric: NutritionMetric, error: Error)
        case rangePicked(metric: NutritionMetric, range: DayRange)

        var eventName: String {
            switch self {
            case .onAppear: return "NutritionMetricDetailView_Appear"
            case .onDisappear: return "NutritionMetricDetailView_Disappear"
            case .loadFail: return "NutritionMetricDetailView_Load_Fail"
            case .rangePicked: return "NutritionMetricDetailView_Range_Picked"
            }
        }

        var parameters: [String: Any]? {
            switch self {
            case .onAppear(let metric), .onDisappear(let metric):
                return ["metric": "\(metric)"]
            case .rangePicked(let metric, let range):
                return ["metric": "\(metric)", "range": range.rawValue]
            case .loadFail(let metric, let error):
                return error.eventParameters.merging(["metric": "\(metric)"]) { $1 }
            }
        }

        var type: LogType {
            switch self {
            case .loadFail: return .warning
            default: return .analytic
            }
        }
    }
}
