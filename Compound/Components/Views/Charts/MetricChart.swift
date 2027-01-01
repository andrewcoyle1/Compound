//
//  MetricChart.swift
//  Compound
//
//  Created by Andrew Coyle on 19/09/2026.
//

import SwiftUI

/// The chart at the top of `MetricDetailView`, drawn with QuickCharts: a summary header, paged
/// scrolling and press-and-hold selection. The stretch of time is picked above it, with the app's own pills.
struct MetricChart: View {
    let series: [TimeSeries]
    let configuration: MetricConfiguration
    /// Overrides `configuration.chartColor`, as `MetricDetailView`'s theme colour does.
    var color: Color?

    @State private var scale: ChartTimeScale = .week
    /// Known once the page is laid out.
    @State private var width: CGFloat?

    /// A scrolling chart keeps where it was scrolled to when its width or its first day changes, which then shows
    /// days it holds nothing for. So another width, first day or range is another chart.
    private struct Identity: Hashable {
        let scale: ChartTimeScale
        let firstDay: Date?
        let width: CGFloat
    }

    /// Every metric here has at most a reading or total a day, so a day would show one point.
    private static let scales: [ChartTimeScale] = [.week, .month, .sixMonths, .year]

    var body: some View {
        VStack(alignment: .leading, spacing: Spacing.m) {
            SegmentPills(options: Self.scales, selection: $scale, title: Self.name(of:))
            if let width {
                chart.id(Identity(scale: scale, firstDay: firstDay, width: width))
                    // The package's header keeps its dates on one line, and would push the page wider than the screen.
                    .dynamicTypeSize(...DynamicTypeSize.xxxLarge)
                    .frame(width: width, alignment: .leading)
            } else {
                Color.clear.frame(height: ChartHeight.regular)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .onGeometryChange(for: CGFloat.self) { $0.size.width.rounded() } action: { width = $0 }
    }

    private var firstDay: Date? {
        series.flatMap(\.data).map(\.date).min().map { Calendar.current.startOfDay(for: $0) }
    }

    private static func name(of scale: ChartTimeScale) -> String {
        switch scale {
        case .day: String(localized: "Day")
        case .week: String(localized: "Week")
        case .month: String(localized: "Month")
        case .sixMonths: String(localized: "6 Months")
        case .year: String(localized: "Year")
        }
    }

    @ViewBuilder private var chart: some View {
        let chartConfiguration = configuration.quickChartsConfiguration(color: color, scale: scale)

        switch configuration.chartType ?? .line {
        case .line:
            LineChart(data: series, configuration: chartConfiguration)
        case .bar:
            BarChart(data: series, configuration: chartConfiguration)
        case .stackedBar:
            StackedBarChart(data: series, configuration: chartConfiguration)
        case .combo:
            ComboChart(data: series, lineSeries: configuration.lineSeriesNames, configuration: chartConfiguration)
        }
    }
}

/// A metric's readings by day, for the plates under `MetricChart`. Every metric has at most one reading a day per
/// series, so a day's readings are exactly what the chart plots at its W and M ranges.
///
/// A day's value is its total across the series for bars (the macros' grams), and the first series'
/// reading for lines, whose other series are derived from it (Weight Trend's trend line), so
/// averaging them together would describe neither.
struct MetricChartReadings {
    struct Day {
        let date: Date
        /// The day's total across the series, or the first series' reading.
        let value: Double

        /// "Today", "Yesterday", "12 Sep", or "12 Sep 2025" outside this year.
        var dateText: String {
            let calendar = Calendar.current
            if calendar.isDateInToday(date) { return String(localized: "Today") }
            if calendar.isDateInYesterday(date) { return String(localized: "Yesterday") }
            if calendar.isDate(date, equalTo: .now, toGranularity: .year) {
                return date.formatted(.dateTime.day().month(.abbreviated))
            }
            return date.formatted(.dateTime.day().month(.abbreviated).year())
        }
    }

    /// Oldest first.
    let days: [Day]
    let isTotal: Bool
    let unit: String
    let singularUnit: String?
    let valueFormat: FloatingPointFormatStyle<Double>

    var latest: Day? { days.last }
    /// Ties go to the most recent day.
    var highest: Day? { days.last { $0.value == days.map(\.value).max() } }
    var lowest: Day? { days.last { $0.value == days.map(\.value).min() } }
    /// Whether the days differ at all, so Highest and Lowest say something Latest doesn't.
    var hasSpread: Bool { Set(days.map(\.value)).count > 1 }
    func unit(for value: Double) -> String { value == 1 ? singularUnit ?? unit : unit }
    var average: Double? {
        days.isEmpty ? nil : days.map(\.value).reduce(0, +) / Double(days.count)
    }

    @MainActor
    init(series: [TimeSeries], configuration: MetricConfiguration) {
        let chartConfiguration = configuration.quickChartsConfiguration(color: nil)
        let isTotal = configuration.isTotalChart
        let calendar = Calendar.current

        var readingsByDay: [Date: [String: [TimeSeriesDatapoint]]] = [:]
        for timeSeries in series {
            for point in timeSeries.data {
                readingsByDay[calendar.startOfDay(for: point.date), default: [:]][timeSeries.name, default: []].append(point)
            }
        }
        let primary = series.first?.name
        self.days = readingsByDay.compactMap { date, points in
            if isTotal {
                return Day(date: date, value: points.values.joined().map(\.value).reduce(0, +))
            }
            // A day with only derived readings isn't a reading day.
            guard let primary, let readings = points[primary], !readings.isEmpty else { return nil }
            return Day(date: date, value: readings.map(\.value).reduce(0, +) / Double(readings.count))
        }
        .sorted { $0.date < $1.date }
        self.isTotal = isTotal
        self.unit = chartConfiguration.unit
        self.singularUnit = configuration.singularUnit
        self.valueFormat = configuration.valueFormat
    }
}

@MainActor
extension MetricConfiguration {
    /// Bars and stacked bars are daily totals; lines are readings. A combo chart's bars are a daily
    /// total too, but its line is the level they are compared against, so bucketing them apart would
    /// put the two on different footings: both are averaged into a daily rate instead.
    fileprivate var isTotalChart: Bool { chartType == .bar || chartType == .stackedBar }

    /// Totals are whole numbers, save a muscle's half sets, as are the combo chart's calories; readings keep the
    /// decimals they need.
    fileprivate var valueFormat: FloatingPointFormatStyle<Double> {
        if keepsHalves { return .number.precision(.fractionLength(0...1)) }
        return .number.precision(.fractionLength(isTotalChart || chartType == .combo ? 0 : decimals))
    }

    /// Bars are daily totals — steps, sets, calories — so a week or month bucket adds them up and the
    /// header shows the daily average, as Health does for steps. Lines are readings such as weight or
    /// a one-rep max, so buckets average them.
    fileprivate func quickChartsConfiguration(color: Color?, scale: ChartTimeScale = .week) -> ChartConfiguration {
        let isTotal = isTotalChart
        let unit = isMacrosChart ? (macrosYAxisSuffix ?? " g") : yAxisSuffix

        return ChartConfiguration(
            aggregation: isTotal ? .sum : .average,
            summary: isTotal ? .dailyAverage : .combined,
            unit: unit.trimmingCharacters(in: .whitespaces),
            singularUnit: singularUnit ?? "",
            valueFormat: valueFormat,
            // One range, so that the chart draws no picker of its own.
            availableScales: [scale],
            initialScale: scale,
            seriesColors: seriesColors(color: color ?? chartColor),
            height: 220,
            accessibilityTitle: title
        )
    }

    /// A single colour paints every series. The macros chart keeps the
    /// protein, carbs and fat colours used everywhere else in the app.
    private func seriesColors(color: Color?) -> [Color] {
        // The bars first, then the line, matching the order a combo chart's series are given in.
        if chartType == .combo, let lineSeriesColor {
            return [color ?? ChartConfiguration().seriesColors.first ?? .accentColor, lineSeriesColor]
        }
        if isMacrosChart {
            return [Color.protein, Color.carbs, Color.fat]
        }
        if let color {
            return [color]
        }
        return ChartConfiguration().seriesColors
    }
}
