//
//  WeightTrendPresenter.swift
//  Compound
//
//  Created by Cursor on 07/02/2026.
//

import SwiftUI

@Observable
@MainActor
class WeightTrendPresenter {

    private let interactor: WeightTrendInteractor
    private let router: WeightTrendRouter

    private(set) var cachedTrendEntries: [WeightTrendEntry] = []
    private(set) var cachedTimeSeries: [TimeSeries] = []

    var currentUser: UserModel? {
        interactor.currentUser
    }

    init(interactor: WeightTrendInteractor, router: WeightTrendRouter) {
        self.interactor = interactor
        self.router = router
        rebuildCaches()
    }

    func onAddWeightPressed() {
        router.showLogWeightView()
    }

    func onDismissPressed() {
        router.dismissScreen()
    }

    private func rebuildCaches() {
        let entries = interactor.bodyMeasurements.filter { $0.deletedAt == nil && $0.weightKg != nil }

        let scaleData = entries.compactMap { entry -> TimeSeriesDatapoint? in
            guard let weightKg = entry.weightKg else { return nil }
            return TimeSeriesDatapoint(id: entry.id, date: entry.date, value: UnitConversion.convertWeight(weightKg, to: weightUnit))
        }

        let sortedEntries = entries.sorted { $0.date < $1.date }
        let sortedPairs = sortedEntries.compactMap { entry -> (date: Date, value: Double)? in
            guard let weightKg = entry.weightKg else { return nil }
            return (date: entry.date, value: weightKg)
        }

        let trendPairs = WeightTrendCalculator.trend(data: sortedPairs)

        cachedTrendEntries = zip(sortedEntries, trendPairs).map { entry, pair in
            WeightTrendEntry(id: entry.id, date: pair.date, trendValue: pair.value)
        }

        var series: [TimeSeries] = [
            TimeSeries(name: String(localized: "Scale Weight"), data: scaleData)
        ]

        if trendPairs.count >= 2 {
            let trendData = trendPairs.map { pair in
                TimeSeriesDatapoint(
                    id: "trend-\(pair.date.timeIntervalSince1970)",
                    date: pair.date,
                    value: UnitConversion.convertWeight(pair.value, to: weightUnit)
                )
            }
            series.append(TimeSeries(name: String(localized: "Trend Weight"), data: trendData))
        }

        cachedTimeSeries = series
    }
}

extension WeightTrendPresenter: @MainActor MetricDetailPresenter {
    typealias Entry = WeightTrendEntry

    var entries: [WeightTrendEntry] {
        cachedTrendEntries
    }

    var timeSeries: [TimeSeries] {
        cachedTimeSeries
    }

    var methodInfo: MethodInfo? {
        .weightTrend
    }

    /// Weight is stored in kilograms. The smoothing runs in kilograms and converts afterwards —
    /// the conversion is linear, so it is the same curve.
    private var weightUnit: WeightUnitPreference {
        interactor.currentUser?.submittedWeightUnitPreference ?? .kilograms
    }

    func displayValue(for entry: WeightTrendEntry) -> String {
        UnitConversion.formatWeight(entry.trendValue, unit: weightUnit)
    }

    var configuration: MetricConfiguration {
        // Scale Weight and Trend Weight used to share one colour and one line style, so the two
        // series were indistinguishable. Drawing Scale Weight as bars and Trend Weight as the line
        // (the same combo pattern Energy Balance uses) separates them by shape, not colour alone.
        MetricConfiguration(
            title: String(localized: "Weight Trend"),
            analyticsName: "WeightTrendView",
            yAxisSuffix: " \(weightUnit.abbreviation)",
            seriesNames: [String(localized: "Scale Weight"), String(localized: "Trend Weight")],
            showsAddButton: true,
            sectionHeader: "Trend History",
            emptyStateMessage: String(localized: "No weight entries"),
            chartColor: Color.Metric.scaleWeight,
            chartType: .combo,
            lineSeriesNames: [String(localized: "Trend Weight")],
            lineSeriesColor: Color.Metric.scaleWeight
        )
    }

    func onViewAppear() {
        interactor.trackScreenEvent(event: Event.onAppear)
    }

    func onViewDisappear() {
        interactor.trackEvent(event: Event.onDisappear)
    }

    /// Was a no-op. `rebuildCaches()` runs in `init`, so the screen had data — but it never picked
    /// up a weight logged through its own "Add" button, which routes to LogWeight and comes back.
    func onAppear() async {
        rebuildCaches()
    }

    func onAddPressed() {
        onAddWeightPressed()
    }

    var supportsDeletion: Bool { true }

    func onDeleteEntry(_ entry: WeightTrendEntry) async {
        guard let bodyEntry = interactor.bodyMeasurements.first(where: { $0.id == entry.id }) else { return }
        let updatedEntry = bodyEntry.withCleared(.weightKg)
        interactor.trackEvent(event: Event.deleteEntryStart)
        do {
            try await interactor.saveBodyMeasurement(bodyMeasurement: updatedEntry)
            interactor.trackEvent(event: Event.deleteEntrySuccess)
        } catch {
            interactor.trackEvent(event: Event.deleteEntryFail(error: error))
            // Was `try?`. The refresh below re-reads unchanged data, so a failed delete put the row
            // straight back with nothing said about why.
            router.showSimpleAlert(title: String(localized: "Unable to Delete Entry"), subtitle: String(localized: "Please try again."))
            return
        }
        rebuildCaches()
    }
}

extension WeightTrendPresenter {
    enum Event: LoggableEvent {
        case onAppear
        case onDisappear
        case deleteEntryStart
        case deleteEntrySuccess
        case deleteEntryFail(error: Error)

        var eventName: String {
            switch self {
            case .onAppear: return "WeightTrendView_Appear"
            case .onDisappear: return "WeightTrendView_Disappear"
            case .deleteEntryStart: return "WeightTrendView_DeleteEntry_Start"
            case .deleteEntrySuccess: return "WeightTrendView_DeleteEntry_Success"
            case .deleteEntryFail: return "WeightTrendView_DeleteEntry_Fail"
            }
        }

        var parameters: [String: Any]? {
            switch self {
            case .deleteEntryFail(let error):
                return error.eventParameters
            default:
                return nil
            }
        }

        var type: LogType {
            switch self {
            case .deleteEntryFail: return .severe
            default: return .analytic
            }
        }
    }
}

// MARK: - Coach

extension WeightTrendPresenter {
    func onAskCoachPressed() {
        router.showCoach(context: CoachContext(kind: .weightTrend, title: String(localized: "Weight Trend")))
    }
}
