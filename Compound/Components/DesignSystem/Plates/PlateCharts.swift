//
//  PlateCharts.swift
//  Compound
//

import Charts
import SwiftUI

struct TrendPoint: Identifiable, Equatable {
    let date: Date
    let value: Double
    var id: Date { date }
}

/// The scale and the words of a trend, worked out apart from its drawing.
enum TrendScale {
    /// The values' range with room above and below, so that a flat line is not drawn as a cliff.
    /// `leastSpan` is the least the axis covers, in the metric's unit.
    static func domain(_ values: [Double], leastSpan: Double) -> ClosedRange<Double> {
        guard let low = values.min(), let high = values.max() else { return 0...1 }
        let span = max(high - low, leastSpan, .leastNormalMagnitude)
        let middle = (low + high) / 2
        return (middle - span * 0.75)...(middle + span * 0.65)
    }

    /// The point nearest to a date, for a finger that is between two.
    static func nearest(to date: Date, in points: [TrendPoint]) -> TrendPoint? {
        points.min { abs($0.date.timeIntervalSince(date)) < abs($1.date.timeIntervalSince(date)) }
    }
}

/// A line that draws itself to today, where a dot lands. To its plate's edges, with no axes: the figure
/// over it says what matters.
struct TrendLine: View {
    let points: [TrendPoint]
    var color: Color
    var leastSpan: Double = 1
    var lineWidth: CGFloat = PlateMetrics.line
    /// The point a finger is on. Nil hides the scrubbing and puts the dot on the last point.
    var scrubbed: Binding<Date?>?

    @State private var drawn = 0.0

    var body: some View {
        let marked = scrubbed?.wrappedValue.flatMap { TrendScale.nearest(to: $0, in: points) } ?? points.last
        let domain = TrendScale.domain(points.map(\.value), leastSpan: leastSpan)
        Chart {
            ForEach(points) { point in
                AreaMark(x: .value("Date", point.date), yStart: .value("Base", domain.lowerBound), yEnd: .value("Value", point.value))
                    .foregroundStyle(color.opacity(0.14))
                LineMark(x: .value("Date", point.date), y: .value("Value", point.value))
                    .foregroundStyle(color)
                    .lineStyle(StrokeStyle(lineWidth: lineWidth, lineCap: .round, lineJoin: .round))
            }
            .interpolationMethod(.monotone)
            if let marked {
                PointMark(x: .value("Date", marked.date), y: .value("Value", marked.value))
                    .symbol {
                        Circle()
                            .fill(color)
                            .stroke(Color.surface, lineWidth: 3)
                            .frame(width: Spacing.m, height: Spacing.m)
                            .scaleEffect(drawn == 1 ? 1 : 0.01)
                    }
            }
        }
        .chartXAxis(.hidden)
        .chartYAxis(.hidden)
        .chartLegend(.hidden)
        .chartYScale(domain: domain)
        // Room for the dot at the end of the line.
        .chartXScale(range: .plotDimension(startPadding: 0, endPadding: Spacing.l))
        .modifier(Scrubbing(selection: scrubbed))
        .mask(alignment: .leading) {
            GeometryReader { geometry in
                Rectangle().frame(width: geometry.size.width * drawn)
            }
        }
        .reducedMotionAnimation(.plate, value: points)
        .onAppear {
            withReducedMotionAnimation(.grow) { drawn = 1 }
        }
    }
}

private struct Scrubbing: ViewModifier {
    let selection: Binding<Date?>?

    func body(content: Content) -> some View {
        if let selection {
            content.chartXSelection(value: selection)
        } else {
            content
        }
    }
}

/// A figure over time, on a big plate: the figure, the change in words, and the line. A finger along the
/// line moves the dot, and the figure rolls to that day.
struct TrendPlate: View {
    let title: String
    let points: [TrendPoint]
    let unit: String
    let color: Color
    /// "−1.2", and "kg since Nov 29".
    var change: String?
    var changeDetail: String?
    var method: MethodInfo?
    var leastSpan: Double = 1
    let format: (Double) -> String

    @State private var scrubbed: Date?

    private var marked: TrendPoint? {
        scrubbed.flatMap { TrendScale.nearest(to: $0, in: points) } ?? points.last
    }

    var body: some View {
        VStack(alignment: .leading, spacing: PlateMetrics.padding) {
            HStack(alignment: .top) {
                VStack(alignment: .leading, spacing: 0) {
                    Figure(marked.map { format($0.value) } ?? Format.placeholder, unit: unit, font: .figureHuge)
                    HStack(spacing: Spacing.xs) {
                        Text(verbatim: caption)
                            .plateFont(.detailStrong)
                            .foregroundStyle(.inkSecondary)
                        if let method { MethodInfoButton(method, color: .inkSecondary) }
                    }
                }
                Spacer(minLength: Spacing.s)
                if let change {
                    VStack(alignment: .trailing, spacing: 0) {
                        Text(verbatim: change).plateFont(.figure)
                        if let changeDetail {
                            Text(verbatim: changeDetail).plateFont(.note).foregroundStyle(.inkSecondary)
                        }
                    }
                    .opacity(scrubbed == nil ? 1 : 0)
                    .accessibilityElement(children: .combine)
                }
            }
            .padding([.horizontal, .top], Spacing.l)
            TrendLine(points: points, color: color, leastSpan: leastSpan, scrubbed: $scrubbed)
                .frame(height: ChartHeight.regular)
                .accessibilityElement(children: .ignore)
                .accessibilityLabel(Text(verbatim: title))
        }
        .plateSurface()
        .sensoryFeedback(.selection, trigger: scrubbed == nil ? nil : marked?.date)
    }

    private var caption: String {
        guard scrubbed != nil, let marked else { return title }
        return marked.date.formatted(.dateTime.weekday(.abbreviated).month(.abbreviated).day())
    }
}

struct WeekBar: Identifiable, Equatable {
    let id: Date
    let letter: String
    let spoken: String
    let amount: Double
    /// Its bar is an empty track.
    var isToCome = false
    var isToday = false
}

/// Seven days as bars against a target, rising left to right. The target is one line across, with its
/// figure.
struct WeekBars: View {
    let days: [WeekBar]
    let target: Double?
    var color: Color = .calories
    var height: CGFloat = 120
    /// "2,400", over the line, and in what VoiceOver reads.
    let format: (Double) -> String

    private var top: Double { max(days.map(\.amount).max() ?? 0, target ?? 0, 1) * 1.08 }

    var body: some View {
        VStack(spacing: Spacing.s) {
            HStack(alignment: .bottom, spacing: Spacing.s) {
                ForEach(Array(days.enumerated()), id: \.element.id) { index, day in
                    RisingBar(fraction: day.isToCome ? 0 : day.amount / top, index: index, color: color, radius: Radius.s)
                        .background(.quietFill, in: .rect(cornerRadius: Radius.s, style: .continuous))
                        .accessibilityElement()
                        .accessibilityLabel(Text(verbatim: day.spoken))
                        .accessibilityValue(Text(verbatim: day.isToCome ? "" : format(day.amount)))
                }
            }
            .overlay(alignment: .bottom) { targetLine }
            .frame(height: height)
            HStack(spacing: Spacing.s) {
                ForEach(days) { day in
                    Text(verbatim: day.letter)
                        .plateFont(day.isToday ? .noteStrong : .note)
                        .foregroundStyle(day.isToday ? Color.inkPrimary : .inkSecondary)
                        .frame(maxWidth: .infinity)
                }
            }
            .dynamicTypeSize(...DynamicTypeSize.xLarge)
            .accessibilityHidden(true)
        }
    }

    @ViewBuilder
    private var targetLine: some View {
        if let target, target > 0 {
            GeometryReader { geometry in
                Rectangle()
                    .fill(.inkPrimary)
                    .frame(height: PlateMetrics.ring)
                    .overlay(alignment: .trailing) {
                        Text(verbatim: format(target))
                            .plateFont(.noteStrong)
                            .monospacedDigit()
                            .padding(.horizontal, Spacing.s)
                            .padding(.vertical, Spacing.xxs)
                            .background(Color.surface, in: .capsule)
                            .fixedSize()
                    }
                    .offset(y: geometry.size.height * (1 - target / top))
            }
            .accessibilityElement()
            .accessibilityLabel("Target")
            .accessibilityValue(Text(verbatim: format(target)))
        }
    }
}

/// Weeks as bars, over the band they should land in. One inside it is the full color, one below it is
/// pale. It always goes with an ⓘ: the band is a finding with limits, not a rule.
struct BandBars: View {
    let values: [Double]
    let band: ClosedRange<Double>
    /// "10 to 20", written over the chart beside a piece of the band: in the band, a tall bar ran into it.
    let bandLabel: String
    var height: CGFloat = 200
    let format: (Double) -> String

    private var top: Double { max(values.max() ?? 0, band.upperBound) * 1.2 }

    var body: some View {
        VStack(spacing: Spacing.s) {
            HStack(spacing: Spacing.xs) {
                RoundedRectangle(cornerRadius: Radius.s, style: .continuous)
                    .fill(Color.canvas)
                    .frame(width: Spacing.l, height: Spacing.m)
                Text(verbatim: bandLabel).plateFont(.noteStrong).foregroundStyle(.inkSecondary)
            }
            .frame(maxWidth: .infinity, alignment: .trailing)
            HStack(alignment: .bottom, spacing: Spacing.m) {
                ForEach(Array(values.enumerated()), id: \.offset) { index, value in
                    RisingBar(
                        fraction: value / top,
                        index: index,
                        color: value < band.lowerBound ? .muscleSoft : Color.Metric.muscleGroups
                    )
                }
            }
            .background(alignment: .bottom) { bandMark }
            .frame(height: height)
            HStack(spacing: Spacing.m) {
                ForEach(Array(values.enumerated()), id: \.offset) { _, value in
                    Text(verbatim: format(value))
                        .plateFont(.figureSmall)
                        .lineLimit(1)
                        .minimumScaleFactor(0.6)
                        .frame(maxWidth: .infinity)
                }
            }
            // Eight in a row: any larger, they are cut to dots.
            .dynamicTypeSize(...DynamicTypeSize.large)
        }
        .accessibilityElement(children: .combine)
    }

    private var bandMark: some View {
        GeometryReader { geometry in
            let unit = geometry.size.height / top
            RoundedRectangle(cornerRadius: PlateMetrics.padding, style: .continuous)
                .fill(Color.canvas)
                .frame(height: (band.upperBound - band.lowerBound) * unit)
                .offset(y: geometry.size.height - band.upperBound * unit)
        }
    }
}

struct ScaleBand: Identifiable, Equatable {
    let name: String
    /// "0.40 to 0.49"
    let range: String
    let bounds: Range<Double>
    var id: String { name }
}

/// Where one value falls among published bands. The band it is in is black, and the orange mark is the
/// value. It is for screening and never says what a person's health is, so it always goes with an ⓘ.
struct BandScale: View {
    let value: Double
    let bands: [ScaleBand]

    var body: some View {
        HStack(alignment: .top, spacing: Spacing.xs) {
            ForEach(bands) { band in
                let isIn = band.bounds.contains(value)
                VStack(alignment: .leading, spacing: Spacing.xs) {
                    Capsule()
                        .fill(isIn ? AnyShapeStyle(.tint) : AnyShapeStyle(.quietFill))
                        .frame(height: PlateMetrics.bar)
                        .overlay {
                            if isIn {
                                GeometryReader { geometry in
                                    let share = (value - band.bounds.lowerBound) / (band.bounds.upperBound - band.bounds.lowerBound)
                                    Capsule()
                                        .fill(Color.Metric.workouts)
                                        .frame(width: Spacing.xs, height: Spacing.l)
                                        .position(x: geometry.size.width * share, y: geometry.size.height / 2)
                                }
                            }
                        }
                    Text(verbatim: band.name).plateFont(.noteStrong)
                    Text(verbatim: band.range).plateFont(.note).foregroundStyle(.inkSecondary)
                }
                .foregroundStyle(isIn ? Color.inkPrimary : .inkSecondary)
                .frame(maxWidth: .infinity, alignment: .leading)
                .accessibilityElement(children: .combine)
                .accessibilityAddTraits(isIn ? .isSelected : [])
            }
        }
        .minimumScaleFactor(0.7)
    }
}

/// From where they started, to now, to the goal. What is left is the big figure; the three points are on
/// the line under it. With a date it needs its ⓘ.
struct GoalPath: View {
    struct Point: Equatable {
        let figure: String
        let label: String
    }

    let left: String
    let unit: String
    let detail: String
    var method: MethodInfo?
    /// How far along, 0 to 1.
    let fraction: Double
    let start: Point
    let now: Point
    let goal: Point

    var body: some View {
        VStack(alignment: .leading, spacing: Spacing.l) {
            VStack(alignment: .leading, spacing: 0) {
                Figure(left, unit: unit, font: .figureHuge)
                HStack(spacing: Spacing.xs) {
                    Text(verbatim: detail).plateFont(.detailStrong).foregroundStyle(.inkSecondary)
                    if let method { MethodInfoButton(method, color: .inkSecondary) }
                }
            }
            GrowBar(fraction: fraction, height: PlateMetrics.ringStroke)
            HStack(alignment: .top) {
                point(start, .leading)
                Spacer()
                point(now, .center)
                Spacer()
                point(goal, .trailing)
            }
        }
        .padding(Spacing.l)
        .frame(maxWidth: .infinity, alignment: .leading)
        .plateSurface()
    }

    private func point(_ point: Point, _ alignment: HorizontalAlignment) -> some View {
        VStack(alignment: alignment, spacing: 0) {
            Text(verbatim: point.figure).plateFont(.figureSmall)
            Text(verbatim: point.label).plateFont(.note).foregroundStyle(.inkSecondary)
        }
        .accessibilityElement(children: .combine)
    }
}
