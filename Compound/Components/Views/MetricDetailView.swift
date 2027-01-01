import SwiftUI

@MainActor
protocol MetricDetailPresenter {
    associatedtype Entry: MetricEntry

    var entries: [Entry] { get }
    var timeSeries: [TimeSeries] { get }
    var configuration: MetricConfiguration { get }
    /// When non-nil, this view is used instead of the default `MetricChart` (e.g. for Energy Balance's line+bar chart).
    var customChartView: AnyView? { get }
    /// When non-nil, a contribution grid is shown instead of the default chart. Give it every day
    /// there is, not a fixed window: the grid scrolls back through whatever it's handed.
    var contributionSeries: TimeSeries? { get }
    /// Whether the entry rows offer a Delete swipe. Defaults to false: most of these screens show
    /// values derived from meals, workouts or the user profile, and their `onDeleteEntry` is a
    /// documented no-op — the swipe action was offered on every one of them regardless, so
    /// "Delete" appeared to work and silently did nothing.
    var supportsDeletion: Bool { get }
    /// The value shown in an entry row, for screens whose stored unit differs from the displayed
    /// one. Weight is stored in kilograms and body circumferences in centimetres, so a screen whose
    /// `Entry` is the stored model has to convert somewhere. Defaults to the entry's own
    /// `displayValue`.
    func displayValue(for entry: Entry) -> String

    func onAppear() async
    /// Screen analytics. Every one of these screens is routed, so each conformer logs its own
    /// `…_Appear` / `…_Disappear`; there is deliberately no default.
    func onViewAppear()
    func onViewDisappear()
    func onAddPressed()
    func onDismissPressed()
    func onDeleteEntry(_ entry: Entry) async
    /// The method behind a derived figure, for an ⓘ in the toolbar. `nil` for logged values.
    var methodInfo: MethodInfo? { get }
    /// A section shown above Show All Data, for a figure that needs a reading as well as a chart
    /// (a ratio's screening band, say). `nil` for most screens.
    var summarySection: AnyView? { get }
}

extension MetricDetailPresenter {
    var customChartView: AnyView? { nil }
    var contributionSeries: TimeSeries? { nil }
    var supportsDeletion: Bool { false }
    var methodInfo: MethodInfo? { nil }
    var summarySection: AnyView? { nil }

    func displayValue(for entry: Entry) -> String {
        entry.displayValue
    }

    func onDeleteEntry(_ entry: Entry) async {
        // Default no-op for presenters that don't support deletion
    }
}

struct MetricDetailView<Presenter: MetricDetailPresenter>: View {

    @State var presenter: Presenter
    var themeColor: Color?
    /// Every one of these screens is pushed, where the system Back button closes it. Only a
    /// screen that is also presented as a sheet asks for its own Close.
    var showsCloseButton: Bool

    init(presenter: Presenter, themeColor: Color? = nil, showsCloseButton: Bool = false) {
        _presenter = State(initialValue: presenter)
        self.themeColor = themeColor
        self.showsCloseButton = showsCloseButton
    }

    var body: some View {
        let configuration = presenter.configuration
        let timeSeries = presenter.timeSeries
        let isEmpty = presenter.entries.isEmpty

        ScrollView {
            VStack(alignment: .leading, spacing: Spacing.m) {
                if isEmpty {
                    empty(configuration: configuration)
                } else {
                    chart(configuration: configuration, series: timeSeries)
                        .padding(Spacing.l)
                        .plateSurface()
                        .settles(0)
                    if usesMetricChart {
                        MetricReadingPlates(readings: MetricChartReadings(series: timeSeries, configuration: configuration))
                    }
                    if let summary = presenter.summarySection {
                        summary.settles(2)
                    }
                    AllEntriesPlate(presenter: presenter).settles(3)
                }
            }
            .padding(.horizontal, Spacing.l)
            .padding(.vertical, Spacing.s)
        }
        .scrollIndicators(.hidden)
        .foregroundStyle(.inkPrimary)
        .background(Color.canvas)
        .navigationTitle(Text(verbatim: configuration.title))
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            toolbarContent
        }
        .modifier(MetricAddFoot(configuration: configuration, isShown: configuration.showsAddButton && !isEmpty) { presenter.onAddPressed() })
        .onFirstTask {
            await presenter.onAppear()
        }
        .onAppear { presenter.onViewAppear() }
        .onDisappear { presenter.onViewDisappear() }
    }

    /// Whether the chart is `MetricChart`, rather than the contribution grid or a custom chart.
    private var usesMetricChart: Bool {
        presenter.contributionSeries == nil && presenter.customChartView == nil
    }

    @ViewBuilder
    private func chart(configuration: MetricConfiguration, series: [TimeSeries]) -> some View {
        if let contributionSeries = presenter.contributionSeries {
            // A week per column, seven weekdays down the rows, scrolling back through every week
            // there is data for. No frame: the chart's height follows from its square size.
            ContributionChart(
                data: [contributionSeries],
                configuration: ChartConfiguration(
                    aggregation: .sum,
                    unit: configuration.contributionUnit,
                    seriesColors: [themeColor ?? configuration.chartColor ?? .green],
                    goal: 1,
                    accessibilityTitle: configuration.title
                )
            )
            .padding(.vertical)
        } else if let customChart = presenter.customChartView {
            customChart
                .frame(minHeight: 300)
                .padding(.vertical)
        } else {
            MetricChart(series: series, configuration: configuration, color: themeColor)
        }
    }

    @ToolbarContentBuilder
    private var toolbarContent: some ToolbarContent {
        if showsCloseButton {
            ToolbarItem(placement: .cancellationAction) {
                Button(role: .close) {
                    presenter.onDismissPressed()
                }
            }
        }

        if let info = presenter.methodInfo {
            ToolbarItem(placement: .topBarTrailing) {
                MethodInfoButton(info)
            }
        }
    }

    /// The shortest way to begin, so that an empty metric is not a dead end.
    @ViewBuilder
    private func empty(configuration: MetricConfiguration) -> some View {
        if configuration.showsAddButton {
            EmptyPlate(
                title: String(localized: "Nothing here yet"),
                detail: configuration.emptyStateMessage,
                actionTitle: configuration.addActionTitle
            ) { presenter.onAddPressed() }
        } else {
            ProgressNote(title: String(localized: "Nothing here yet"), detail: configuration.emptyStateMessage)
        }
    }
}

/// The latest reading, and the highest and the lowest where the days differ. The chart says the average.
/// They are of every day there is, not of the days the chart has scrolled to, so a note says since when.
private struct MetricReadingPlates: View {
    let readings: MetricChartReadings

    var body: some View {
        VStack(alignment: .leading, spacing: Spacing.s) {
            plates
            if readings.hasSpread, let first = readings.days.first {
                Text("Highest and lowest since \(first.date.formatted(.dateTime.day().month(.abbreviated).year())).")
                    .plateFont(.note)
                    .foregroundStyle(.inkSecondary)
            }
        }
    }

    private var plates: some View {
        PlateGrid(columns: 3) {
            if let latest = readings.latest { plate(String(localized: "Latest"), latest).settles(1) }
            if readings.hasSpread {
                if let highest = readings.highest { plate(String(localized: "Highest"), highest).settles(2) }
                if let lowest = readings.lowest { plate(String(localized: "Lowest"), lowest).settles(3) }
            }
        }
    }

    private func plate(_ title: String, _ day: MetricChartReadings.Day) -> some View {
        PlateCard(title: title, figure: day.value.formatted(readings.valueFormat), unit: readings.unit(for: day.value), detail: day.dateText)
    }
}

private struct MetricAddFoot: ViewModifier {
    let configuration: MetricConfiguration
    let isShown: Bool
    let action: () -> Void

    func body(content: Content) -> some View {
        if isShown {
            content.footAction(configuration.addActionTitle, symbol: configuration.addActionSystemImage, action: action)
        } else {
            content
        }
    }
}

/// The way to every entry, on a page of its own: listing them under the chart buried what is below it.
struct AllEntriesPlate<Presenter: MetricDetailPresenter>: View {
    let presenter: Presenter

    var body: some View {
        // Pushed with the page's own router rather than through each of the thirty-odd presenters that
        // share this view, which would each need the same route.
        RouterReader { router in
            Button {
                router.showScreen(.push) { _ in
                    MetricAllDataView(presenter: presenter)
                }
            } label: {
                HStack(spacing: Spacing.s) {
                    Text("Every Entry").plateFont(.plateTitle).frame(maxWidth: .infinity, alignment: .leading)
                    Text(presenter.entries.count, format: .number).plateFont(.figureSmall)
                }
                .padding(Spacing.l)
                .plateSurface()
            }
            .buttonStyle(.platePress)
            .accessibilityElement(children: .combine)
        }
    }
}
