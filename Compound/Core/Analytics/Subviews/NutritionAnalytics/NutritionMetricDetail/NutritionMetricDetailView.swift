//
//  NutritionMetricDetailView.swift
//  Compound
//

import SwiftUI

/// One thing that was eaten, day by day, beside the plan. A day with nothing logged is dashed.
struct NutritionMetricDetailView: View {
    @State var presenter: NutritionMetricDetailPresenter
    @State private var picked: Date?

    private var color: Color { presenter.isCalories ? .calories : presenter.metric.chartColor }

    var body: some View {
        let page = presenter.page
        ScrollView {
            VStack(alignment: .leading, spacing: Spacing.m) {
                if !presenter.hasLoaded {
                    LoadingPlates(count: 2, height: ChartHeight.regular)
                } else if presenter.entries.isEmpty && page.figures.isEmpty {
                    EmptyPlate(
                        title: String(localized: "Nothing here yet"),
                        detail: presenter.configuration.emptyStateMessage,
                        actionTitle: String(localized: "Log Food")
                    ) { presenter.onAddPressed() }
                } else {
                    filled(page)
                }
            }
            .padding(.horizontal, Spacing.l)
            .padding(.vertical, Spacing.s)
        }
        .scrollIndicators(.hidden)
        .foregroundStyle(.inkPrimary)
        .background(Color.canvas)
        .navigationTitle(Text(verbatim: presenter.title))
        .navigationBarTitleDisplayMode(.inline)
        .footAction(String(localized: "Log Food"), symbol: Symbol.add) { presenter.onAddPressed() }
        .onFirstTask { await presenter.onAppear() }
        .onAppear { presenter.onViewAppear() }
        .onDisappear { presenter.onViewDisappear() }
    }

    @ViewBuilder
    private func filled(_ page: NutritionMetricDetailPresenter.Page) -> some View {
        let figures = page.figures
        let bar = figures.bars.first { $0.date == picked }
        ProgressHeadline(
            figure: (bar == nil ? figures.average : bar?.reading.amount).map(presenter.text) ?? Format.placeholder,
            unit: bar == nil || presenter.range == .year ? String(localized: "\(presenter.unit) a day") : presenter.unit,
            side: bar.map { $0.date.formatted(.dateTime.month(.abbreviated).day()) } ?? page.fromTarget.map(presenter.signed),
            sideDetail: bar.map(standing) ?? (page.fromTarget == nil ? nil : String(localized: "from your target"))
        )
        .settles(0)
        DayBars(bars: figures.bars, color: color, average: figures.average, picked: $picked, spoken: spoken)
            .settles(1)
        SegmentPills(options: DayRange.allCases, selection: $presenter.range, title: \.title)
        if let macros = page.macros {
            PlateGrid(columns: 3) {
                macro(NutritionMetric.protein.title, macros.proteinGrams, .protein).settles(2)
                macro(NutritionMetric.carbs.title, macros.carbGrams, .carbs).settles(3)
                macro(NutritionMetric.fat.title, macros.fatGrams, .fat).settles(4)
            }
        }
        ProgressNote(title: page.note.title, detail: page.note.detail, method: page.note.method)
            .settles(5)
        AllEntriesPlate(presenter: presenter).settles(6)
    }

    private func macro(_ title: String, _ grams: Double, _ color: Color) -> some View {
        PlateCard(title: title, figure: Format.grams(grams), detail: String(localized: "a day"), surface: .hue(color))
    }

    private func standing(_ bar: DailyFigures.Bar) -> String {
        if bar.isToday { return String(localized: "so far") }
        if presenter.range == .year { return String(localized: "a week's mean") }
        switch bar.reading {
        case .missing: return String(localized: "nothing logged")
        case .leftOut: return String(localized: "not all there")
        case .counted: return bar.date.formatted(.dateTime.weekday(.wide))
        }
    }

    private func spoken(_ bar: DailyFigures.Bar) -> String {
        let day = bar.date.formatted(.dateTime.weekday(.wide).month(.wide).day())
        guard let amount = bar.reading.amount else { return "\(day), \(String(localized: "nothing logged"))" }
        return "\(day), \(presenter.text(amount)) \(presenter.unit)"
    }
}

extension CoreRouter {
    /// `themeColor` is what the routers that open it ask with; each metric has its own color.
    func showNutritionMetricDetailView(metric: NutritionMetric, delegate: NutritionMetricDetailDelegate, themeColor: Color? = nil) {
        router.showScreen(.push) { router in
            builder.nutritionMetricDetailView(router: router, metric: metric, delegate: delegate)
        }
    }
}

extension CoreBuilder {
    func nutritionMetricDetailView(router: AnyRouter, metric: NutritionMetric, delegate: NutritionMetricDetailDelegate) -> some View {
        NutritionMetricDetailView(
            presenter: NutritionMetricDetailPresenter(
                interactor: interactor,
                router: CoreRouter(router: router, builder: self),
                metric: metric
            )
        )
    }
}

#Preview("Calories") {
    let builder = CoreBuilder(interactor: CoreInteractor(container: DevPreview.shared.container()))
    RouterView { router in
        builder.nutritionMetricDetailView(router: router, metric: .calories, delegate: NutritionMetricDetailDelegate())
    }
}

#Preview("Fiber") {
    let builder = CoreBuilder(interactor: CoreInteractor(container: DevPreview.shared.container()))
    RouterView { router in
        builder.nutritionMetricDetailView(router: router, metric: .fiber, delegate: NutritionMetricDetailDelegate())
    }
}
