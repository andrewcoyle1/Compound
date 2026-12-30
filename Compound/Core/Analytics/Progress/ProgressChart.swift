//
//  ProgressChart.swift
//  Compound
//

import Charts
import SwiftUI

/// A series from edge to edge with no axes: the figure over it says what matters. A finger along it
/// moves the black line, and VoiceOver steps it one point at a time.
struct ProgressChart: View {
    let series: ProgressSeries
    let figures: ProgressFigures
    /// Where the goal is, as stored, drawn as a dashed line.
    var goal: Double?
    /// The days it covers, where a chart beside it must cover the same ones.
    var days: ClosedRange<Date>?
    /// The point a finger is on. Nil for a chart that is only looked at.
    var scrubbed: Binding<Date?>?

    @State private var drawn = 0.0

    private var color: Color { series.metric.color }
    private var isBars: Bool { series.metric.isDailyMean }

    private func shown(_ value: Double) -> Double { figures.inUnit(value, series.unit) }

    private var domain: ClosedRange<Double> {
        let values = (series.points + series.readings).map(\.value) + [goal].compactMap { $0 }
            + series.band.flatMap { [$0.low, $0.high] }
        guard !isBars else { return 0...max(1, (values.max() ?? 1) * 1.08) }
        return TrendScale.domain(values.map(shown), leastSpan: figures.leastSpan(series.unit))
    }

    private var marked: TrendPoint? {
        scrubbed?.wrappedValue.flatMap { TrendScale.nearest(to: $0, in: series.points) }
    }

    var body: some View {
        let domain = domain
        Chart {
            if let gap = series.gap {
                RectangleMark(xStart: .value("From", gap.lowerBound), xEnd: .value("To", gap.upperBound))
                    .foregroundStyle(.quietFill)
            }
            if isBars { bars } else { line(domain) }
            if let goal {
                RuleMark(y: .value("Goal", shown(goal)))
                    .foregroundStyle(.inkPrimary)
                    .lineStyle(StrokeStyle(lineWidth: PlateMetrics.dash, dash: [3, 5]))
            }
            if let marked, !isBars {
                RuleMark(x: .value("Date", marked.date))
                    .foregroundStyle(.inkPrimary)
                    .lineStyle(StrokeStyle(lineWidth: PlateMetrics.dash))
            }
            if !isBars, let point = marked ?? series.points.last {
                PointMark(x: .value("Date", point.date), y: .value("Value", shown(point.value)))
                    .symbol { dot(marked == nil ? color : .inkPrimary) }
            }
        }
        .chartXAxis(.hidden)
        .chartYAxis(.hidden)
        .chartLegend(.hidden)
        .chartYScale(domain: domain)
        .modifier(ChartDays(days: days))
        .modifier(ChartScrubbing(selection: scrubbed))
        .mask(alignment: .leading) {
            GeometryReader { geometry in
                Rectangle().frame(width: geometry.size.width * drawn)
            }
        }
        .reducedMotionAnimation(.plate, value: series)
        .onAppear {
            withReducedMotionAnimation(.grow) { drawn = 1 }
        }
    }

    @ChartContentBuilder
    private var bars: some ChartContent {
        ForEach(series.points) { point in
            BarMark(
                x: .value("Date", point.date, unit: series.pointDays == 1 ? .day : .weekOfYear),
                y: .value("Value", shown(point.value))
            )
            .foregroundStyle(point == marked ? Color.inkPrimary : color)
            .clipShape(.rect(cornerRadius: Radius.s, style: .continuous))
        }
    }

    @ChartContentBuilder
    private func line(_ domain: ClosedRange<Double>) -> some ChartContent {
        ForEach(series.band) { point in
            AreaMark(x: .value("Date", point.date), yStart: .value("Low", shown(point.low)), yEnd: .value("High", shown(point.high)))
                .foregroundStyle(color.opacity(0.22))
        }
        .interpolationMethod(.monotone)
        ForEach(series.points) { point in
            if series.band.isEmpty {
                AreaMark(
                    x: .value("Date", point.date),
                    yStart: .value("Base", domain.lowerBound),
                    yEnd: .value("Value", shown(point.value))
                )
                .foregroundStyle(color.opacity(0.14))
            }
            LineMark(x: .value("Date", point.date), y: .value("Value", shown(point.value)))
                .foregroundStyle(color)
                .lineStyle(StrokeStyle(lineWidth: PlateMetrics.line, lineCap: .round, lineJoin: .round))
        }
        .interpolationMethod(.monotone)
        ForEach(series.readings) { point in
            PointMark(x: .value("Date", point.date), y: .value("Reading", shown(point.value)))
                .symbolSize(24)
                .foregroundStyle(color.opacity(0.45))
        }
    }

    private func dot(_ fill: Color) -> some View {
        Circle()
            .fill(fill)
            .stroke(Color.surface, lineWidth: 3)
            .frame(width: Spacing.m, height: Spacing.m)
    }
}

private struct ChartDays: ViewModifier {
    let days: ClosedRange<Date>?

    func body(content: Content) -> some View {
        if let days {
            content.chartXScale(domain: days, range: .plotDimension(startPadding: 0, endPadding: Spacing.l))
        } else {
            content.chartXScale(range: .plotDimension(startPadding: 0, endPadding: Spacing.l))
        }
    }
}

private struct ChartScrubbing: ViewModifier {
    let selection: Binding<Date?>?

    func body(content: Content) -> some View {
        if let selection {
            content.chartXSelection(value: selection)
        } else {
            content
        }
    }
}

/// A small line on a plate.
struct ProgressSpark: View {
    let series: ProgressSeries

    var body: some View {
        if series.points.count > 1 {
            TrendLine(points: series.points, color: series.metric.color, leastSpan: 0, lineWidth: PlateMetrics.line - 1)
        }
    }
}
