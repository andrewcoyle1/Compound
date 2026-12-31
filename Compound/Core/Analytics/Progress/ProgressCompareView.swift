//
//  ProgressCompareView.swift
//  Compound
//
//  Two figures over the same days, one above the other. A finger reads the same day on both.
//

import SwiftUI

struct ProgressCompareDelegate {
    let first: ProgressMetric
    var second: ProgressMetric?
}

@MainActor
protocol ProgressCompareInteractor: GlobalInteractor, ProgressReading { }

extension CoreInteractor: ProgressCompareInteractor { }

@Observable
@MainActor
final class ProgressComparePresenter {
    private let interactor: ProgressCompareInteractor
    private let defaults: UserDefaults
    private let calendar = Calendar.current
    private let first: ProgressMetric

    /// Nil until another is picked, which shows the first there is.
    private var picked: ProgressMetric?

    var range: ProgressRange {
        didSet {
            guard range != oldValue else { return }
            range.store(in: defaults)
        }
    }

    init(interactor: ProgressCompareInteractor, delegate: ProgressCompareDelegate, defaults: UserDefaults = .standard) {
        self.interactor = interactor
        self.defaults = defaults
        first = delegate.first
        picked = delegate.second
        range = .stored(in: defaults)
    }

    struct Page {
        let first: ProgressSeries
        let second: ProgressSeries?
        /// What the first can be put beside: whatever has a line in this time.
        let others: [ProgressSeries]
        let days: ClosedRange<Date>
    }

    var figures: ProgressFigures { interactor.progressFigures }

    private struct Shown: Hashable {
        let picked: ProgressMetric?
        let range: ProgressRange
    }

    @ObservationIgnored private let remembered = Remembered<Page>()

    /// It goes through every log, so it is kept until one of them changes: a finger along the lines draws the
    /// screen again and again.
    var page: Page {
        remembered.value(on: Date(), for: Shown(picked: picked, range: range)) { readPage() }
    }

    private func readPage() -> Page {
        let reader = interactor.progressReader(range: range, calendar: calendar)
        let settings = interactor.analyticsSettings
        let fixed: [ProgressMetric] = [.weight, .eaten, .protein, .expenditure, .steps, .bodyFat]
        let all = fixed.map(reader.series) + Array(reader.lifts.prefix(3)) + reader.tapes.prefix(3).map { reader.tape($0) }
        let others = all.filter { series in
            series.metric != first && series.points.count > 1 && !(series.metric == .weight && settings.isWeightHidden)
        }
        return Page(
            first: reader.series(first),
            second: others.first { $0.metric == picked } ?? others.first,
            others: others,
            days: reader.start...max(reader.now, reader.start)
        )
    }

    func onViewAppear() {
        interactor.trackScreenEvent(event: Event.onAppear(first))
    }

    func onPicked(_ metric: ProgressMetric) {
        picked = metric
        interactor.trackEvent(event: Event.picked(metric))
    }

    enum Event: LoggableEvent {
        case onAppear(ProgressMetric)
        case picked(ProgressMetric)

        var eventName: String {
            switch self {
            case .onAppear: return "ProgressCompareView_Appear"
            case .picked: return "ProgressCompareView_Metric_Picked"
            }
        }

        var parameters: [String: Any]? {
            switch self {
            case .onAppear(let metric), .picked(let metric): return ["metric": metric.eventName]
            }
        }

        var type: LogType { .analytic }
    }
}

struct ProgressCompareView: View {
    @State var presenter: ProgressComparePresenter
    @State private var scrubbed: Date?

    var body: some View {
        let page = presenter.page
        ScrollView {
            VStack(alignment: .leading, spacing: Spacing.l) {
                readout(page.first, days: page.days)
                if let second = page.second {
                    readout(second, days: page.days)
                } else {
                    ProgressNote(title: String(localized: "Nothing else has a line in this time"))
                }
                ProgressRangePicker(range: $presenter.range)
                others(page)
                if page.second != nil {
                    ProgressNote(
                        title: String(localized: "Side by side, and no more"),
                        detail: String(localized: "Two lines that move together don't show that one caused the other.")
                    )
                }
            }
            .padding(.horizontal, Spacing.l)
            .padding(.vertical, Spacing.s)
        }
        .scrollIndicators(.hidden)
        .foregroundStyle(.inkPrimary)
        .background(Color.canvas)
        .navigationTitle(title(page))
        .navigationBarTitleDisplayMode(.inline)
        .onAppear { presenter.onViewAppear() }
    }

    private func title(_ page: ProgressComparePresenter.Page) -> Text {
        guard let second = page.second else { return Text(verbatim: page.first.name) }
        return Text("\(page.first.name) and \(second.name)")
    }

    private func readout(_ series: ProgressSeries, days: ClosedRange<Date>) -> some View {
        let figures = presenter.figures
        let marked = scrubbed.flatMap { TrendScale.nearest(to: $0, in: series.points) }
        return VStack(alignment: .leading, spacing: Spacing.s) {
            ProgressHeadline(
                figure: (marked?.value ?? series.figure).map { figures.figure($0, series.unit) } ?? Format.placeholder,
                unit: figures.label(series.unit),
                side: series.name,
                sideDetail: marked.map { $0.date.formatted(.dateTime.month(.abbreviated).day()) }
                    ?? (series.metric.isDailyMean ? String(localized: "a day") : nil)
            )
            if series.points.count > 1 {
                ProgressChart(series: series, figures: figures, days: days, scrubbed: $scrubbed)
                    .frame(height: ChartHeight.regular)
                    .padding(.horizontal, -Spacing.l)
                    .accessibilityHidden(true)
            }
        }
        // Another metric or range is another line, which draws itself.
        .id("\(series.id)-\(presenter.range.rawValue)")
    }

    private func others(_ page: ProgressComparePresenter.Page) -> some View {
        ScrollView(.horizontal) {
            HStack(spacing: Spacing.s) {
                ForEach(page.others) { series in
                    Button(series.name) { presenter.onPicked(series.metric) }
                        .buttonStyle(PickStyle(isPicked: series.metric == page.second?.metric))
                }
            }
            .padding(.horizontal, Spacing.l)
        }
        .scrollIndicators(.hidden)
        .padding(.horizontal, -Spacing.l)
        .sensoryFeedback(.selection, trigger: page.second?.metric)
    }
}

extension CoreBuilder {
    func progressCompareView(delegate: ProgressCompareDelegate) -> some View {
        ProgressCompareView(presenter: ProgressComparePresenter(interactor: interactor, delegate: delegate))
    }
}

extension CoreRouter {
    func showProgressCompareView(delegate: ProgressCompareDelegate) {
        router.showScreen(.push) { _ in
            builder.progressCompareView(delegate: delegate)
        }
    }
}

#Preview {
    let builder = CoreBuilder(interactor: CoreInteractor(container: DevPreview.shared.container()))
    RouterView { _ in
        builder.progressCompareView(delegate: ProgressCompareDelegate(first: .weight))
    }
}
