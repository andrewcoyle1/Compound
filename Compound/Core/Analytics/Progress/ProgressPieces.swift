//
//  ProgressPieces.swift
//  Compound
//
//  What the Progress tab and a metric's screen are both made of.
//

import SwiftUI

/// The range, one of three. The same one everywhere.
struct ProgressRangePicker: View {
    @Binding var range: ProgressRange

    var body: some View {
        SegmentPills(options: ProgressRange.allCases, selection: $range, title: \.title)
    }
}

/// The screen's one figure, as big as it goes, with what it is against at its end.
struct ProgressHeadline: View {
    let figure: String
    var unit: String?
    var side: String?
    var sideDetail: String?

    @Environment(\.dynamicTypeSize) private var dynamicTypeSize

    var body: some View {
        let layout = dynamicTypeSize.isAccessibilitySize
            ? AnyLayout(VStackLayout(alignment: .leading, spacing: 0))
            : AnyLayout(HStackLayout(alignment: .lastTextBaseline, spacing: Spacing.s))
        layout {
            Figure(figure, unit: unit, font: .hero)
                .frame(maxWidth: .infinity, alignment: .leading)
            if side != nil || sideDetail != nil {
                VStack(alignment: dynamicTypeSize.isAccessibilitySize ? .leading : .trailing, spacing: 0) {
                    if let side {
                        Text(verbatim: side).plateFont(.figureSmall).contentTransition(.numericText())
                    }
                    if let sideDetail {
                        Text(verbatim: sideDetail).plateFont(.detail).foregroundStyle(.inkSecondary)
                    }
                }
                .lineLimit(1)
                .fixedSize()
            }
        }
        .accessibilityElement(children: .combine)
    }
}

/// What a figure means, in a sentence or two on a plate.
struct ProgressNote: View {
    var symbol: String?
    let title: String
    var detail: String?
    var method: MethodInfo?
    /// Yellow: something is going the wrong way.
    var isWarning = false

    var body: some View {
        HStack(alignment: .top, spacing: Spacing.m) {
            if let symbol {
                Image(systemName: symbol).plateFont(.plateTitle).accessibilityHidden(true)
            }
            VStack(alignment: .leading, spacing: Spacing.xxs) {
                Text(verbatim: title).plateFont(.plateTitle)
                if let detail {
                    Text(verbatim: detail)
                        .plateFont(.detail)
                        .foregroundStyle(isWarning ? Color.onMetric : .inkSecondary)
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .accessibilityElement(children: .combine)
            if let method { MethodInfoButton(method, color: isWarning ? .onMetric : .inkSecondary) }
        }
        .padding(Spacing.l)
        .foregroundStyle(isWarning ? Color.onMetric : .inkPrimary)
        .plateSurface(isWarning ? .hue(.warning) : .surface)
    }
}

/// How a series reads on a plate: its change where it has one, else where it stands.
struct ProgressPlateText {
    let figure: String?
    let unit: String?
    let detail: String

    /// `isBig` is the plate with a line, which leads with the change.
    init(_ series: ProgressSeries, figures: ProgressFigures, isBig: Bool) {
        let stands = series.figure.map { figures.figure($0, series.unit) }
        if case .needs(let count) = series.verdict {
            figure = series.isEmpty ? nil : stands
            unit = series.isEmpty ? nil : figures.label(series.unit)
            detail = String(localized: "\(count) more readings")
        } else if isBig, let change = series.change {
            figure = figures.change(change, series.unit)
            unit = figures.label(series.unit)
            detail = String(localized: "now \(stands ?? Format.placeholder)")
        } else {
            figure = stands
            unit = series.metric.isDailyMean || series.metric == .expenditure ? nil : figures.label(series.unit)
            detail = Self.standing(series, figures: figures)
        }
    }

    private static func standing(_ series: ProgressSeries, figures: ProgressFigures) -> String {
        switch series.metric {
        case .expenditure:
            guard let change = series.change, series.verdict == .moved else { return String(localized: "kcal a day, level") }
            return String(localized: "kcal a day, \(figures.change(change, .kcal))")
        case .steps: return String(localized: "a day")
        case .eaten: return String(localized: "kcal a day")
        case .protein: return String(localized: "g a day")
        default:
            guard let change = series.change else { return "" }
            return figures.change(change, series.unit)
        }
    }
}
