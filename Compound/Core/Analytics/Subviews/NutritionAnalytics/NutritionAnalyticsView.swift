import SwiftUI

struct NutritionAnalyticsDelegate {
    
}

/// Today's energy and macros against their targets, the last week's mean, and every nutrient that was logged.
struct NutritionAnalyticsView: View {

    @Environment(\.scenePhase) private var scenePhase
    @State var presenter: NutritionAnalyticsPresenter
    let delegate: NutritionAnalyticsDelegate

    var body: some View {
        PlanPage(title: String(localized: "Nutrition"), subtitle: String(localized: "today")) {
            PlateGrid {
                ForEach(presenter.macros, id: \.metric) { macro($0) }
            }
            PlateCard(
                title: String(localized: "A Usual Day"),
                figure: presenter.macrosAverageText,
                unit: "kcal",
                detail: presenter.macrosSubtitle,
                action: { presenter.onMacrosPressed(themeColor: NutritionMetric.macros.chartColor) }
            )
            ForEach(presenter.nutrientGroups) { group in
                LibraryHeading(title: group.title)
                nutrients(group)
            }
        }
        .onAppear { presenter.onViewAppear() }
        .onDisappear { presenter.onViewDisappear() }
        // `.task`, not `.onFirstTask`: the plates say today, so they re-read whenever the screen comes
        // back into view (after a detail screen closes, say), not only the first time.
        .task { await presenter.loadData() }
        .onChange(of: scenePhase) { _, newPhase in
            if newPhase == .active {
                Task { await presenter.loadData() }
            }
        }
        .onNotificationReceived(name: Constants.remoteDataSyncDidComplete) { _ in
            Task { await presenter.loadData() }
        }
    }

    private func macro(_ macro: NutritionAnalyticsPresenter.Macro) -> some View {
        let color = macro.metric.chartColor
        return PlateCard(
            title: macro.metric.title,
            figure: presenter.dailyTotals == nil ? Format.placeholder : macro.value.formatted(.number.precision(.fractionLength(0))),
            unit: macro.metric.unit,
            detail: macro.target.map { String(localized: "of \($0.formatted(.number.precision(.fractionLength(0))))") },
            action: { presenter.onBreakdownMetricPressed(macro.metric, themeColor: color) },
            chart: {
                MacroProgressChart(current: macro.value, target: macro.target, maxValue: macro.maxValue, color: color, unit: macro.metric.unit)
                    .padding(.horizontal, PlateMetrics.padding)
                    .padding(.bottom, PlateMetrics.padding)
            }
        )
    }

    private func nutrients(_ group: NutritionAnalyticsPresenter.NutrientGroup) -> some View {
        VStack(spacing: 0) {
            ForEach(group.nutrients, id: \.metric) { nutrient in
                let figure = presenter.formatBreakdown(nutrient.value, unit: nutrient.metric.unit)
                let isMissing = figure == Format.placeholder
                Button { presenter.onBreakdownMetricPressed(nutrient.metric, themeColor: nutrient.metric.chartColor) } label: {
                    HStack(alignment: .firstTextBaseline, spacing: Spacing.m) {
                        Text(verbatim: nutrient.metric.title)
                            .plateFont(isMissing ? .detail : .detailStrong)
                            .frame(maxWidth: .infinity, alignment: .leading)
                            .multilineTextAlignment(.leading)
                        if isMissing {
                            Text(verbatim: figure).plateFont(.detail)
                        } else {
                            Figure(figure, unit: nutrient.metric.unit, font: .figureSmall)
                        }
                    }
                    .foregroundStyle(isMissing ? .inkSecondary : .inkPrimary)
                    .padding(.horizontal, PlateMetrics.padding)
                    .frame(minHeight: PlateMetrics.target)
                    .contentShape(.rect)
                }
                .buttonStyle(.platePress)
                .accessibilityElement(children: .ignore)
                .accessibilityLabel(Text(verbatim: nutrient.metric.title))
                .accessibilityValue(isMissing ? Text("Nothing logged") : Text(verbatim: "\(figure) \(nutrient.metric.unit)"))
                .accessibilityAddTraits(.isButton)
            }
        }
        .padding(.vertical, Spacing.xs)
        .plateSurface()
    }
}

extension CoreBuilder {
    
    func nutritionAnalyticsView(router: AnyRouter, delegate: NutritionAnalyticsDelegate) -> some View {
        NutritionAnalyticsView(
            presenter: NutritionAnalyticsPresenter(
                interactor: interactor,
                router: CoreRouter(router: router, builder: self)
            ),
            delegate: delegate
        )
    }
    
}

extension CoreRouter {
    
    func showNutritionAnalyticsView(delegate: NutritionAnalyticsDelegate) {
        router.showScreen(.push) { router in
            builder.nutritionAnalyticsView(router: router, delegate: delegate)
        }
    }
    
}

#Preview {
    let container = DevPreview.shared.container()
    let builder = CoreBuilder(interactor: CoreInteractor(container: container))
    let delegate = NutritionAnalyticsDelegate()
    
    return RouterView { router in
        builder.nutritionAnalyticsView(router: router, delegate: delegate)
    }
    
}
