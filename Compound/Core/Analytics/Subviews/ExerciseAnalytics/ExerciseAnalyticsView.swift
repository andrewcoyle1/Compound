import SwiftUI

struct ExerciseAnalyticsDelegate {

}

struct ExerciseAnalyticsView: View {

    @State var presenter: ExerciseAnalyticsPresenter
    let delegate: ExerciseAnalyticsDelegate

    var body: some View {
        let logged = presenter.exerciseCards.filter { $0.latest1RM > 0 }
        let waiting = presenter.exerciseCards.filter { $0.latest1RM <= 0 }
        PlanPage(title: String(localized: "Exercises"), subtitle: String(localized: "estimated one-rep max")) {
            if logged.isEmpty {
                ProgressNote(
                    symbol: Symbol.exercise,
                    title: String(localized: "Nothing here yet"),
                    detail: String(localized: "Log a workout to track your estimated one-rep max.")
                )
            } else {
                PlateGrid {
                    ForEach(logged) { item in card(item) }
                }
            }
            if !waiting.isEmpty {
                PlateRows(title: String(localized: "Not Logged Yet")) {
                    ForEach(waiting) { item in
                        TapRow(title: item.name) { open(item) }
                    }
                }
            }
        }
        .toolbar {
            ToolbarItem(placement: .topBarTrailing) { MethodInfoButton(.estimatedOneRepMax) }
        }
        .onFirstTask {
            await presenter.loadData()
        }
        .onAppear {
            presenter.onViewAppear()
        }
        .onDisappear {
            presenter.onViewDisappear()
        }
    }

    private func card(_ item: ExerciseCardItem) -> some View {
        PlateCard(
            title: item.name,
            figure: item.latest1RM.formatted(.number.precision(.fractionLength(0...1))),
            unit: item.unitText,
            action: { open(item) },
            chart: {
                if item.sparklineData.count > 1 {
                    TrendLine(
                        points: item.sparklineData.map { TrendPoint(date: $0.date, value: $0.value) },
                        color: .doneMark
                    )
                    .frame(height: PlateMetrics.action)
                    .accessibilityHidden(true)
                }
            }
        )
    }

    private func open(_ item: ExerciseCardItem) {
        presenter.onExercisePressed(templateId: item.templateId, name: item.name, themeColor: Color.Metric.exercises)
    }
}

extension CoreBuilder {

    func exerciseAnalyticsView(router: AnyRouter, delegate: ExerciseAnalyticsDelegate) -> some View {
        ExerciseAnalyticsView(
            presenter: ExerciseAnalyticsPresenter(
                interactor: interactor,
                router: CoreRouter(router: router, builder: self)
            ),
            delegate: delegate
        )
    }

}

extension CoreRouter {

    func showExerciseAnalyticsView(delegate: ExerciseAnalyticsDelegate) {
        router.showScreen(.push) { router in
            builder.exerciseAnalyticsView(router: router, delegate: delegate)
        }
    }

}

#Preview {
    let container = DevPreview.shared.container()
    let builder = CoreBuilder(interactor: CoreInteractor(container: container))
    let delegate = ExerciseAnalyticsDelegate()

    return RouterView { router in
        builder.exerciseAnalyticsView(router: router, delegate: delegate)
    }

}
