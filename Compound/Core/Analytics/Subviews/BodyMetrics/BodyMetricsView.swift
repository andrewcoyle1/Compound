import SwiftUI

struct BodyMetricsDelegate {
    /// Pushed from Analytics, where the system Back button closes it. Search still presents it as
    /// a sheet, which needs its own Close.
    var isPushed = false
}

/// Every place there is a figure for, with its line, and what hasn't been measured in one row at the end.
struct BodyMetricsView: View {

    @State var presenter: BodyMetricsPresenter
    let delegate: BodyMetricsDelegate

    var body: some View {
        PlanPage(title: String(localized: "Body Metrics"), subtitle: String(localized: "the latest of each")) {
            ForEach(presenter.measuredSections) { section in
                LibraryHeading(title: section.header)
                PlateGrid {
                    ForEach(section.cards) { card in
                        plate(Reading(card)) {
                            presenter.onMeasurementPressed(card.id, themeColor: card.id.color)
                        }
                    }
                }
            }
            ratios
            unmeasured
            ChoiceRow(title: String(localized: "Progress Photos"), symbol: Symbol.camera, isPicked: false) {
                presenter.onProgressPhotosPressed()
            }
            .padding(.top, Spacing.s)
        }
        .footAction(String(localized: "Measure"), symbol: Symbol.measurement) { presenter.onMeasurePressed() }
        .toolbar {
            if delegate.isPushed == false {
                ToolbarItem(placement: .topBarLeading) {
                    Button(role: .close) { presenter.onDismissPressed() }
                }
            }
        }
        .onAppear { presenter.onViewAppear() }
        .onDisappear { presenter.onViewDisappear() }
    }

    /// Waist-to-height and waist-to-hip, worked out from what was measured.
    @ViewBuilder
    private var ratios: some View {
        let cards = presenter.measuredRatios
        if !cards.isEmpty {
            LibraryHeading(title: String(localized: "Ratios"))
            PlateGrid {
                ForEach(cards) { card in
                    plate(Reading(card)) {
                        presenter.onRatioPressed(card.id, themeColor: .Metric.measurements)
                    }
                }
            }
        }
    }

    @ViewBuilder
    private var unmeasured: some View {
        let types = presenter.unmeasured
        if !types.isEmpty {
            LibraryHeading(title: String(localized: "Not measured yet"))
            FlowLayout(spacing: Spacing.s) {
                ForEach(types, id: \.self) { type in
                    Button(type.displayTitle, systemImage: Symbol.add) { presenter.onUnmeasuredPressed(type) }
                        .buttonStyle(PickStyle(isPicked: false))
                }
            }
        }
    }

    private func plate(_ reading: Reading, action: @escaping () -> Void) -> some View {
        PlateCard(title: reading.title, figure: reading.figure, unit: reading.unit, detail: reading.day, action: action) {
            if reading.points.count > 1 {
                TrendLine(points: reading.points, color: reading.color, leastSpan: 0)
                    .frame(height: ChartHeight.spark)
                    .accessibilityHidden(true)
            }
        }
    }
}

/// What a plate says, of a measurement or of a ratio.
@MainActor
private struct Reading {
    let title: String
    let figure: String
    var unit: String?
    let color: Color
    let points: [TrendPoint]

    /// The day of the latest one.
    var day: String? { points.last?.date.formatted(.dateTime.month(.abbreviated).day()) }

    init(_ card: BodyMetricCardModel) {
        title = card.title
        figure = card.latestValueText
        unit = card.unitText
        color = card.id.color
        points = card.sparklineData.map { TrendPoint(date: $0.date, value: $0.value) }
    }

    init(_ card: BodyRatioCardModel) {
        title = card.title
        figure = card.latestValueText
        color = Color.Metric.measurements
        points = card.sparklineData.map { TrendPoint(date: $0.date, value: $0.value) }
    }
}

extension CoreBuilder {

    func bodyMetricsView(router: AnyRouter, delegate: BodyMetricsDelegate) -> some View {
        BodyMetricsView(
            presenter: BodyMetricsPresenter(
                interactor: interactor,
                router: CoreRouter(router: router, builder: self)
            ),
            delegate: delegate
        )
    }

}

extension CoreRouter {

    func showBodyMetricsView(delegate: BodyMetricsDelegate) {
        router.showScreen(delegate.isPushed ? .push : .sheet) { router in
            builder.bodyMetricsView(router: router, delegate: delegate)
        }
    }
}

#Preview {
    let container = DevPreview.shared.container()
    let builder = CoreBuilder(interactor: CoreInteractor(container: container))
    let delegate = BodyMetricsDelegate()

    return RouterView { router in
        builder.bodyMetricsView(router: router, delegate: delegate)
    }
    
}
