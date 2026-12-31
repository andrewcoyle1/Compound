//
//  CoachBlockView.swift
//  Compound
//
//  What the coach drew under an answer.
//

import SwiftUI

struct CoachBlockView: View {

    let block: CoachBlock
    /// A chat from another day says which, as its figures are from then.
    var isPast = false
    /// Nil where nothing can be asked, which leaves the questions out.
    var onAsk: ((String) -> Void)?
    let onAction: (CoachDrawing.Action) -> Void

    var body: some View {
        switch CoachDrawing(block: block) {
        case .followUps(let questions): followUps(questions)
        case .actions(let actions): buttons(actions)
        case .trend(let trend): snapshot { CoachTrendCard(trend: trend) }
        case .targets(let targets): snapshot { CoachTargetsCard(targets: targets, asOf: block.asOf) }
        case .stats(let stats): snapshot { statGrid(stats) }
        case nil: snapshot { fallback }
        }
    }

    /// VoiceOver reads the server's own words for a drawing.
    private func snapshot<Content: View>(@ViewBuilder _ content: () -> Content) -> some View {
        VStack(alignment: .leading, spacing: Spacing.xs) {
            content()
            if isPast, let date = Date(dayKey: String(block.asOf.prefix(10))) {
                Text("As of \(date.formatted(date: .abbreviated, time: .omitted))")
                    .plateFont(.note)
                    .foregroundStyle(.inkSecondary)
                    .padding(.horizontal, Spacing.xs)
            }
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(Text(verbatim: block.fallback))
    }

    private var fallback: some View {
        Text(verbatim: block.fallback)
            .plateFont(.detail)
            .coachCard()
    }

    private func statGrid(_ stats: [CoachDrawing.Stat]) -> some View {
        PlateGrid {
            ForEach(Array(stats.enumerated()), id: \.offset) { _, stat in
                VStack(alignment: .leading, spacing: Spacing.xxs) {
                    Text(verbatim: stat.title).plateFont(.detailStrong).foregroundStyle(.inkSecondary)
                    Figure(CoachWords.figure(stat.value, unit: stat.unit), font: .figure)
                }
                .padding(PlateMetrics.padding)
                .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
                .plateSurface()
            }
        }
    }

    private func buttons(_ actions: [CoachDrawing.Action]) -> some View {
        FlowLayout(spacing: Spacing.s) {
            ForEach(Array(actions.enumerated()), id: \.offset) { _, action in
                Button(action.title) { onAction(action) }
                    .buttonStyle(PickStyle(isPicked: false))
            }
        }
    }

    @ViewBuilder
    private func followUps(_ questions: [String]) -> some View {
        if let onAsk {
            VStack(alignment: .leading, spacing: Spacing.s) {
                Text("Ask Next")
                    .plateFont(.noteStrong)
                    .foregroundStyle(.inkSecondary)
                ForEach(questions, id: \.self) { question in
                    CoachQuestionButton(question: question) { onAsk(question) }
                }
            }
        }
    }
}

/// A question that a tap asks.
struct CoachQuestionButton: View {
    let question: String
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            Text(verbatim: question)
                .plateFont(.detailStrong)
                .multilineTextAlignment(.leading)
                .padding(.horizontal, Spacing.l)
                .padding(.vertical, Spacing.s)
                .frame(minHeight: PlateMetrics.target)
                .background(.surface, in: RoundedRectangle(cornerRadius: Radius.xl, style: .continuous))
        }
        .buttonStyle(.platePress)
    }
}

/// The smoothed line, or the readings alone. Steps are bars: a day's count stands by itself.
private struct CoachTrendCard: View {
    let trend: CoachDrawing.Trend

    private var color: Color {
        switch trend.metric {
        case .weight: return Color.Metric.scaleWeight
        case .expenditure: return Color.Metric.expenditure
        case .steps: return Color.Metric.steps
        case .exerciseOneRepMax: return Color.Metric.exercises
        }
    }

    private var series: TimeSeries {
        TimeSeries(name: trend.title, data: trend.line.compactMap { point in
            Date(dayKey: point.day).map { TimeSeriesDatapoint(date: $0, value: point.value) }
        })
    }

    var body: some View {
        VStack(alignment: .leading, spacing: Spacing.s) {
            Text(verbatim: trend.title)
                .plateFont(.detailStrong)
                .foregroundStyle(.inkSecondary)
            Figure(CoachWords.figure(trend.line.last?.value, unit: trend.unit), font: .figureLarge)
            ChartThumbnail(data: [series], style: trend.metric == .steps ? .bars : .line, colors: [color], height: ChartHeight.compact / 2)
        }
        .coachCard()
    }
}

private struct CoachTargetsCard: View {
    let targets: CoachDrawing.Targets
    let asOf: String

    private var date: Date? {
        Date(dayKey: String((targets.day ?? asOf).prefix(10)))
    }

    var body: some View {
        VStack(alignment: .leading, spacing: Spacing.s) {
            if let date {
                Text(date, format: .dateTime.day().month(.wide).year())
                    .plateFont(.plateTitle)
            }
            ForEach(Array(targets.rows.enumerated()), id: \.offset) { _, row in
                VStack(alignment: .leading, spacing: Spacing.xxs) {
                    AdaptiveStack(horizontalAlignment: .leading, spacing: Spacing.s) {
                        Text(verbatim: row.nutrient.title)
                            .frame(maxWidth: .infinity, alignment: .leading)
                        Text(verbatim: CoachWords.progress(of: row))
                            .monospacedDigit()
                            .foregroundStyle(.inkSecondary)
                    }
                    .plateFont(.detail)
                    ProgressThumbnail(
                        value: row.value ?? 0, target: row.target, maxValue: max(row.target ?? 0, row.value ?? 0, 1),
                        color: color(of: row.nutrient), height: Spacing.l
                    )
                }
            }
        }
        .coachCard()
    }

    private func color(of nutrient: CoachDrawing.Nutrient) -> Color {
        switch nutrient {
        case .calories: return .calories
        case .protein: return .protein
        case .carbs: return .carbs
        case .fat: return .fat
        }
    }
}

private extension View {
    func coachCard() -> some View {
        padding(Spacing.l)
            .frame(maxWidth: .infinity, alignment: .topLeading)
            .plateSurface()
    }
}

#Preview("Every block") {
    ScrollView {
        VStack(alignment: .leading, spacing: Spacing.m) {
            ForEach(CoachBlock.mocks(answerId: "preview", day: .now)) { block in
                CoachBlockView(block: block, onAsk: { _ in }, onAction: { _ in })
            }
            CoachBlockView(block: .mock(component: "Hologram", props: [:]), isPast: true, onAction: { _ in })
        }
        .padding()
    }
    .background(.canvas)
}
