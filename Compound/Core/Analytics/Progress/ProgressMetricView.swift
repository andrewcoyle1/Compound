//
//  ProgressMetricView.swift
//  Compound
//

import SwiftUI

struct ProgressMetricView: View {
    @State var presenter: ProgressMetricPresenter

    var body: some View {
        let page = presenter.page
        ScrollView {
            VStack(alignment: .leading, spacing: Spacing.m) {
                strip(page)
                ProgressReadout(
                    series: page.series,
                    figures: presenter.figures,
                    goalKg: page.goalKg,
                    changeText: page.series.metric.isDailyMean ? presenter.rangeBeforeText : presenter.rangeText
                )
                // Another metric or range is another line, which draws itself.
                .id("\(page.series.id)-\(presenter.range.rawValue)")
                ProgressRangePicker(range: $presenter.range)
                ProgressNote(title: page.note.title, detail: page.note.detail, method: page.note.method)
            }
            .padding(.horizontal, Spacing.l)
            .padding(.vertical, Spacing.s)
        }
        .scrollIndicators(.hidden)
        .background(Color.canvas)
        .navigationTitle(Text(verbatim: page.series.name))
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            AskCoachToolbarItem { presenter.onAskCoachPressed(page.series) }
            ToolbarItem(placement: .topBarTrailing) {
                Menu {
                    Button("Every Entry", systemImage: Symbol.set) { presenter.onEveryEntryPressed(page.series) }
                } label: {
                    Image(systemName: Symbol.more)
                }
                .accessibilityLabel("More")
            }
        }
        .modifier(MetricFoot(action: presenter.action(for: page.series)))
        .onAppear { presenter.onViewAppear() }
        .onDisappear { presenter.onViewDisappear() }
    }

    private func strip(_ page: ProgressMetricPresenter.Page) -> some View {
        ScrollView(.horizontal) {
            HStack(spacing: Spacing.s) {
                ForEach(page.strip) { series in
                    let isPicked = series.metric == page.series.metric
                    Button { presenter.onMetricPicked(series.metric) } label: {
                        VStack(spacing: 0) {
                            Text(verbatim: series.name).plateFont(.noteStrong)
                            Text(verbatim: series.figure.map { presenter.figures.figure($0, series.unit) } ?? Format.placeholder)
                                .plateFont(.figureMini)
                        }
                        .lineLimit(1)
                        .padding(.horizontal, Spacing.m)
                        .frame(minWidth: 74, maxWidth: 148, minHeight: 66)
                        .plateSurface(isPicked ? .picked : .surface, radius: PlateMetrics.keyRadius)
                    }
                    .buttonStyle(.platePress)
                    .accessibilityElement(children: .combine)
                    .accessibilityAddTraits(isPicked ? .isSelected : [])
                }
            }
            .padding(.horizontal, Spacing.l)
        }
        .scrollIndicators(.hidden)
        .padding(.horizontal, -Spacing.l)
        .sensoryFeedback(.selection, trigger: page.series.id)
    }
}

/// The figure and its line. It holds the finger's place itself, so that a drag redraws only this.
struct ProgressReadout: View {
    let series: ProgressSeries
    let figures: ProgressFigures
    var goalKg: Double?
    /// "in 3 months", under the change.
    let changeText: String

    @State private var scrubbed: Date?

    private var marked: TrendPoint? {
        scrubbed.flatMap { TrendScale.nearest(to: $0, in: series.points) }
    }

    var body: some View {
        VStack(alignment: .leading, spacing: Spacing.s) {
            ProgressHeadline(
                figure: (marked?.value ?? series.figure).map { figures.figure($0, series.unit) } ?? Format.placeholder,
                unit: series.metric.isDailyMean || series.metric == .expenditure
                    ? String(localized: "\(figures.label(series.unit)) a day")
                    : figures.label(series.unit),
                side: side,
                sideDetail: sideDetail
            )
            if series.points.count > 1 {
                ProgressChart(series: series, figures: figures, goal: goalKg, scrubbed: $scrubbed)
                    .frame(height: 1.3 * ChartHeight.regular)
                    .padding(.horizontal, -Spacing.l)
                    .accessibilityElement(children: .ignore)
                    .accessibilityLabel(Text(verbatim: series.name))
                    .accessibilityValue(Text(verbatim: spoken))
                    .accessibilityAdjustableAction(step)
            }
        }
        .sensoryFeedback(.selection, trigger: marked?.date)
    }

    private var side: String? {
        if let marked { return dayText(marked.date) }
        return series.change.map { figures.change($0, series.unit) }
    }

    private var sideDetail: String? {
        guard let marked else { return series.change == nil ? nil : changeText }
        if series.metric.isDailyMean { return series.pointDays > 1 ? String(localized: "a week's mean") : nil }
        guard let last = series.points.last, last != marked else { return String(localized: "the latest") }
        return String(localized: "\(figures.change(last.value - marked.value, series.unit)) since")
    }

    private func dayText(_ date: Date) -> String {
        date.formatted(.dateTime.month(.abbreviated).day())
    }

    private var spoken: String {
        guard let point = marked ?? series.points.last else { return "" }
        return "\(dayText(point.date)), \(figures.figure(point.value, series.unit)) \(figures.label(series.unit))"
    }

    private func step(_ direction: AccessibilityAdjustmentDirection) {
        let last = series.points.count - 1
        let place = marked.flatMap { series.points.firstIndex(of: $0) } ?? last
        switch direction {
        case .increment: scrubbed = series.points[min(last, place + 1)].date
        case .decrement: scrubbed = series.points[max(0, place - 1)].date
        @unknown default: break
        }
    }
}

private struct MetricFoot: ViewModifier {
    let action: ProgressMetricPresenter.Action?

    func body(content: Content) -> some View {
        if let action {
            content.footAction(action.title, symbol: action.symbol, action: action.perform)
        } else {
            content
        }
    }
}

extension CoreRouter {
    func showProgressMetricView(delegate: ProgressMetricDelegate) {
        router.showScreen(.push) { router in
            builder.progressMetricView(router: router, delegate: delegate)
                .opensFromPlate(delegate.metric.id, in: delegate.namespace)
        }
    }
}

extension CoreBuilder {
    func progressMetricView(router: AnyRouter, delegate: ProgressMetricDelegate) -> some View {
        ProgressMetricView(
            presenter: ProgressMetricPresenter(
                interactor: interactor,
                router: CoreRouter(router: router, builder: self),
                delegate: delegate
            )
        )
    }
}

#Preview("Weight") {
    let builder = CoreBuilder(interactor: CoreInteractor(container: DevPreview.shared.container()))
    RouterView { router in
        builder.progressMetricView(router: router, delegate: ProgressMetricDelegate(metric: .weight))
    }
}

#Preview("Steps") {
    let builder = CoreBuilder(interactor: CoreInteractor(container: DevPreview.shared.container()))
    RouterView { router in
        builder.progressMetricView(router: router, delegate: ProgressMetricDelegate(metric: .steps))
    }
}
