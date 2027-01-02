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

/// The others of its kind across the top, to go to the next without going back. The picked one is black.
struct ProgressStrip: View {
    struct Item: Identifiable {
        let id: String
        let name: String
        let figure: String
        let isPicked: Bool
    }

    let items: [Item]
    /// Where a long name is cut, as an exercise's can be any length. Nil shows every name whole.
    var maxChipWidth: CGFloat? = 148
    let action: (String) -> Void

    @Environment(\.dynamicTypeSize) private var dynamicTypeSize

    var body: some View {
        ScrollViewReader { proxy in
            ScrollView(.horizontal) {
                HStack(spacing: Spacing.s) {
                    ForEach(items) { item in
                        Button { action(item.id) } label: { face(item) }
                            .buttonStyle(.platePress)
                            .accessibilityElement(children: .combine)
                            .accessibilityAddTraits(item.isPicked ? .isSelected : [])
                    }
                }
                .padding(.horizontal, Spacing.l)
            }
            .scrollIndicators(.hidden)
            // After the first layout, and again if the chips come later: before that there is nothing to scroll.
            .task(id: items.isEmpty) {
                // Unwrapped: an optional id never equals a chip's own.
                guard let picked = items.first(where: \.isPicked)?.id else { return }
                proxy.scrollTo(picked, anchor: .center)
            }
        }
        .padding(.horizontal, -Spacing.l)
        .sensoryFeedback(.selection, trigger: items.first(where: \.isPicked)?.id)
    }

    private func face(_ item: Item) -> some View {
        VStack(spacing: 0) {
            Text(verbatim: item.name).plateFont(.noteStrong)
            Text(verbatim: item.figure).plateFont(.figureMini)
        }
        .lineLimit(1)
        .padding(.horizontal, Spacing.m)
        .frame(minWidth: 74, maxWidth: dynamicTypeSize.isAccessibilitySize ? nil : maxChipWidth, minHeight: 66)
        .plateSurface(item.isPicked ? .picked : .surface, radius: PlateMetrics.keyRadius)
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
        // Long words go under the figure instead of shrinking it.
        ViewThatFits(in: .horizontal) {
            if !dynamicTypeSize.isAccessibilitySize {
                HStack(alignment: .lastTextBaseline, spacing: Spacing.s) {
                    HeadlineFigure(value: figure, unit: unit).frame(maxWidth: .infinity, alignment: .leading)
                    against(alignment: .trailing)
                }
            }
            VStack(alignment: .leading, spacing: 0) {
                HeadlineFigure(value: figure, unit: unit)
                against(alignment: .leading)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        }
        .accessibilityElement(children: .combine)
    }

    @ViewBuilder
    private func against(alignment: HorizontalAlignment) -> some View {
        if side != nil || sideDetail != nil {
            VStack(alignment: alignment, spacing: 0) {
                if let side {
                    Text(verbatim: side).plateFont(.figureSmall).contentTransition(.numericText())
                }
                if let sideDetail {
                    Text(verbatim: sideDetail).plateFont(.detail).foregroundStyle(.inkSecondary)
                }
            }
            .lineLimit(1)
            .minimumScaleFactor(0.6)
        }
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
            if series.lacksMax {
                detail = ProgressSeries.lacksMaxText
            } else if case .lift = series.metric {
                detail = String(localized: "\(count) more workouts")
            } else {
                detail = String(localized: "\(count) more readings")
            }
        } else if isBig, series.verdict == .level {
            figure = stands
            unit = figures.label(series.unit)
            detail = String(localized: "progress.level", defaultValue: "Level")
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
        case .steps:
            switch series.verdict {
            case .moved: return String(localized: "a day, \(figures.change(series.change ?? 0, .steps))")
            case .level: return String(localized: "a day, level")
            default: return String(localized: "a day")
            }
        case .eaten: return String(localized: "kcal a day")
        case .protein: return String(localized: "g a day")
        default:
            guard let change = series.change else { return "" }
            return figures.change(change, series.unit)
        }
    }
}
