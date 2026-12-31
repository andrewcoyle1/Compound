//
//  ProgressLibraryView.swift
//  Compound
//
//  Everything You Track: every figure with something logged, and the screens that show several at once.
//

import SwiftUI

@MainActor
protocol ProgressLibraryInteractor: GlobalInteractor, ProgressReading { }

extension CoreInteractor: ProgressLibraryInteractor { }

@MainActor
protocol ProgressLibraryRouter: GlobalRouter {
    func showProgressMetricView(delegate: ProgressMetricDelegate)
    func showGoalProgressView(delegate: GoalProgressDelegate, themeColor: Color?)
    func showEnergyBalanceView(delegate: EnergyBalanceDelegate)
    func showWorkoutView(delegate: WorkoutDelegate, themeColor: Color?)
    func showHabitsView(delegate: HabitsDelegate)
    func showNutritionAnalyticsView(delegate: NutritionAnalyticsDelegate)
    func showBodyMetricsView(delegate: BodyMetricsDelegate)
    func showMuscleGroupsView(delegate: MuscleGroupsDelegate)
    func showExerciseAnalyticsView(delegate: ExerciseAnalyticsDelegate)
    func showProgressPhotosView()
    func showYourWeeksView()
    func showThisWeekView()
    func showCustomiseAnalyticsView(delegate: CustomiseAnalyticsDelegate)
}

extension CoreRouter: ProgressLibraryRouter { }

@Observable
@MainActor
final class ProgressLibraryPresenter {
    private let interactor: ProgressLibraryInteractor
    private let router: ProgressLibraryRouter
    private let range: ProgressRange

    var search = ""

    init(interactor: ProgressLibraryInteractor, router: ProgressLibraryRouter, defaults: UserDefaults = .standard) {
        self.interactor = interactor
        self.router = router
        range = .stored(in: defaults)
    }

    /// The screens that show several figures at once.
    enum Overview: String, CaseIterable, Identifiable {
        case thisWeek, weeks, goal, energy, workouts, muscles, exercises, nutrition, body, photos, habits
        var id: String { rawValue }

        var title: String {
            switch self {
            case .thisWeek: return String(localized: "This Week")
            case .weeks: return String(localized: "Weekly Review")
            case .goal: return String(localized: "Goal Progress")
            case .energy: return String(localized: "Energy Balance")
            case .workouts: return String(localized: "Workouts")
            case .muscles: return String(localized: "Muscle Groups")
            case .exercises: return String(localized: "Exercises")
            case .nutrition: return String(localized: "Nutrition")
            case .body: return String(localized: "Body Metrics")
            case .photos: return String(localized: "Progress Photos")
            case .habits: return String(localized: "Habits")
            }
        }

        var symbol: String {
            switch self {
            case .thisWeek: return Symbol.calendar
            case .weeks: return Symbol.week
            case .goal: return Symbol.goal
            case .energy: return Symbol.expenditure
            case .workouts: return Symbol.workout
            case .muscles: return Symbol.muscleGroup
            case .exercises: return Symbol.exercise
            case .nutrition: return Symbol.nutrition
            case .body: return Symbol.measurement
            case .photos: return Symbol.camera
            case .habits: return Symbol.habits
            }
        }
    }

    struct Contents {
        var onTab: [ProgressSeries] = []
        var rest: [ProgressSeries] = []
        var overviews: [Overview] = []

        var isEmpty: Bool { onTab.isEmpty && rest.isEmpty && overviews.isEmpty }
    }

    var figures: ProgressFigures { interactor.progressFigures }

    var isWeightHidden: Bool { interactor.analyticsSettings.isWeightHidden }

    var contents: Contents {
        let everything = self.everything
        return Contents(
            onTab: everything.onTab.filter { matches($0.name) },
            rest: everything.rest.filter { matches($0.name) },
            overviews: Overview.allCases.filter { matches($0.title) }
        )
    }

    private struct Everything {
        let onTab: [ProgressSeries]
        let rest: [ProgressSeries]
    }

    @ObservationIgnored private let remembered = Remembered<Everything>()

    /// Read from every log there is, so kept until one changes: typing in the search only looks through it.
    private var everything: Everything {
        remembered.value(on: Date()) {
            let settings = interactor.analyticsSettings
            let tab = ProgressTab(reader: interactor.progressReader(range: range), goal: nil) { settings.hides($0) }
            let onTab = (tab.weight.isEmpty ? [] : [tab.weight]) + tab.big + tab.small
            let shown = Set(onTab.map(\.metric))
            let order: [ProgressMetric] = [.expenditure, .eaten, .protein, .steps, .bodyFat]
            let rest = order.compactMap { metric in tab.others.first { $0.metric == metric } }
                + tab.tapes
                + tab.lifts.sorted { $0.name.localizedStandardCompare($1.name) == .orderedAscending }
            return Everything(onTab: onTab, rest: rest.filter { !$0.isEmpty && !shown.contains($0.metric) })
        }
    }

    private func matches(_ name: String) -> Bool {
        let words = search.trimmingCharacters(in: .whitespaces)
        return words.isEmpty || name.localizedStandardContains(words)
    }

    /// "82.4 kg", and nothing for a weight that is hidden.
    func value(of series: ProgressSeries) -> String {
        guard let figure = series.figure, series.metric != .weight || !isWeightHidden else { return "" }
        return "\(figures.figure(figure, series.unit)) \(figures.label(series.unit))"
    }

    func onViewAppear() {
        interactor.trackScreenEvent(event: Event.onAppear)
    }

    func onMetricPressed(_ metric: ProgressMetric) {
        router.showProgressMetricView(delegate: ProgressMetricDelegate(metric: metric))
    }

    func onOverviewPressed(_ overview: Overview) {
        switch overview {
        case .thisWeek: router.showThisWeekView()
        case .weeks: router.showYourWeeksView()
        case .goal: router.showGoalProgressView(delegate: GoalProgressDelegate(), themeColor: Color.Metric.goalProgress)
        case .energy: router.showEnergyBalanceView(delegate: EnergyBalanceDelegate())
        default: open(overview)
        }
    }

    private func open(_ overview: Overview) {
        switch overview {
        case .workouts: router.showWorkoutView(delegate: WorkoutDelegate(), themeColor: Color.Metric.workouts)
        case .muscles: router.showMuscleGroupsView(delegate: MuscleGroupsDelegate())
        case .exercises: router.showExerciseAnalyticsView(delegate: ExerciseAnalyticsDelegate())
        case .nutrition: router.showNutritionAnalyticsView(delegate: NutritionAnalyticsDelegate())
        case .body: router.showBodyMetricsView(delegate: BodyMetricsDelegate(isPushed: true))
        case .photos: router.showProgressPhotosView()
        case .habits: router.showHabitsView(delegate: HabitsDelegate())
        case .thisWeek, .weeks, .goal, .energy: break
        }
    }

    func onCustomizePressed() {
        router.showCustomiseAnalyticsView(delegate: CustomiseAnalyticsDelegate())
    }

    enum Event: LoggableEvent {
        case onAppear
        var eventName: String { "ProgressLibraryView_Appear" }
        var parameters: [String: Any]? { nil }
        var type: LogType { .analytic }
    }
}

struct ProgressLibraryView: View {
    @State var presenter: ProgressLibraryPresenter

    var body: some View {
        let contents = presenter.contents
        List {
            figures(String(localized: "On Your Tab"), contents.onTab)
            figures(String(localized: "The Rest"), contents.rest)
            if !contents.overviews.isEmpty {
                Section("Several at Once") {
                    ForEach(contents.overviews) { overview in
                        ListRowButton(title: overview.title, systemImage: overview.symbol) { presenter.onOverviewPressed(overview) }
                    }
                }
            }
        }
        .overlay {
            if contents.isEmpty { ContentUnavailableView.search(text: presenter.search) }
        }
        .searchable(text: $presenter.search, prompt: "A lift, a measurement, a food figure")
        .navigationTitle("Everything You Track")
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItem(placement: .topBarTrailing) {
                Button("Customize Analytics", systemImage: "slider.horizontal.3") { presenter.onCustomizePressed() }
            }
        }
        .onAppear { presenter.onViewAppear() }
    }

    @ViewBuilder
    private func figures(_ title: String, _ series: [ProgressSeries]) -> some View {
        if !series.isEmpty {
            Section(title) {
                ForEach(series) { series in
                    Button { presenter.onMetricPressed(series.metric) } label: {
                        HStack(spacing: Spacing.m) {
                            Text(verbatim: series.name).font(.rowTitle)
                            Spacer(minLength: Spacing.s)
                            Text(verbatim: presenter.value(of: series))
                                .font(.rowDetail)
                                .monospacedDigit()
                                .foregroundStyle(.secondary)
                        }
                        .contentShape(.rect)
                    }
                    .buttonStyle(.plain)
                }
            }
        }
    }
}

extension CoreRouter {
    func showProgressLibraryView() {
        router.showScreen(.push) { router in
            builder.progressLibraryView(router: router)
        }
    }
}

extension CoreBuilder {
    func progressLibraryView(router: AnyRouter) -> some View {
        ProgressLibraryView(
            presenter: ProgressLibraryPresenter(
                interactor: interactor,
                router: CoreRouter(router: router, builder: self)
            )
        )
    }
}

#Preview {
    let builder = CoreBuilder(interactor: CoreInteractor(container: DevPreview.shared.container()))
    RouterView { router in
        builder.progressLibraryView(router: router)
    }
}
