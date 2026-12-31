//
//  AnalyticsView.swift
//  Compound
//
//  Created by Andrew Coyle on 25/09/2025.
//

import SwiftUI

struct AnalyticsDelegate {
    var eventParameters: [String: Any]? {
        nil
    }
}

/// The Progress tab: one range, the goal's change over its line, then the plates of what else changed.
struct AnalyticsView: View {

    @State var presenter: AnalyticsPresenter
    let delegate: AnalyticsDelegate

    private let profileTransitionId = "profile_button_transition"
    @Namespace private var namespace

    var body: some View {
        let tab = presenter.tab
        ScrollView {
            VStack(alignment: .leading, spacing: Spacing.m) {
                if presenter.isOffline {
                    OfflineNote(text: String(localized: "Offline. Everything here is from this iPhone, and new steps come when you're back."))
                }
                ProgressRangePicker(range: $presenter.range)
                lead(tab)
                notes(tab)
                plates(tab)
                if !tab.starters.isEmpty { starters(tab.starters) }
                everything
            }
            .padding(.horizontal, Spacing.l)
            .padding(.vertical, Spacing.s)
            .reducedMotionAnimation(.plate, value: presenter.range)
        }
        .scrollIndicators(.hidden)
        .background(Color.canvas)
        .environment(\.plateZoom, namespace)
        .navigationTitle("Progress")
        .toolbarTitleDisplayMode(.inlineLarge)
        .toolbar { toolbarContent }
        .footCard(foldsBesideTab: true) { foot(tab) }
        .onFirstTask { await presenter.onFirstTask() }
        .onAppear { presenter.onViewAppear(delegate: delegate) }
        .onDisappear { presenter.onViewDisappear(delegate: delegate) }
    }

    // MARK: - The big place

    @ViewBuilder
    private func lead(_ tab: ProgressTab) -> some View {
        switch tab.lead {
        case .weight(let series, let state):
            if presenter.isWeightHidden, !presenter.isPeeking {
                hiddenWeight
            } else {
                weight(series, state)
                if let drift = tab.driftKg.flatMap(presenter.driftText) {
                    Button { presenter.onDriftPressed() } label: {
                        ProgressNote(symbol: Symbol.goal, title: String(localized: "Your weight has drifted"), detail: drift, method: .goalBand)
                    }
                    .buttonStyle(.platePress)
                    .accessibilityHint("Opens your plan")
                }
            }
        case .reached(let series, let goal):
            VStack(alignment: .leading, spacing: 0) {
                heading(
                    String(localized: "You got there."),
                    "\(presenter.goalText(goal)), \(presenter.timeTaken(goal, until: series.points.last?.date ?? Date()))"
                )
                chart(series, goal: goal)
            }
        case .lifts(let risen, let compared):
            VStack(alignment: .leading, spacing: 0) {
                Text("Your lifts").plateFont(.plateTitle).foregroundStyle(.inkSecondary)
                ProgressHeadline(
                    figure: risen.formatted(),
                    side: String(localized: "of \(compared) lifts"),
                    sideDetail: String(localized: "went up")
                )
            }
        case .nothing:
            heading(
                String(localized: "Nothing to compare yet"),
                String(localized: "Do any one of these. Each starts its own line, and you never need them all.")
            )
        }
    }

    private func weight(_ series: ProgressSeries, _ state: ProgressTab.WeightState) -> some View {
        let figures = presenter.figures
        // The change is the figure, unless there is none or it reaches over a time away.
        let change = state == .back || state == .first ? nil : series.change
        let trendKg = series.figure ?? 0
        return VStack(alignment: .leading, spacing: 0) {
            Button { presenter.onMetricPressed(.weight, from: namespace) } label: {
                VStack(alignment: .leading, spacing: 0) {
                    Text("Weight").plateFont(.plateTitle).foregroundStyle(.inkSecondary)
                    ProgressHeadline(
                        figure: change.map { figures.change($0, .bodyWeight) } ?? figures.figure(trendKg, .bodyWeight),
                        unit: figures.label(.bodyWeight),
                        side: presenter.goal.map(presenter.goalText),
                        sideDetail: presenter.goal.flatMap { goal in
                            state == .wrongWay ? String(localized: "your goal") : presenter.goalDateText(goal, trendKg: trendKg)
                        }
                    )
                }
                .contentShape(.rect)
            }
            .buttonStyle(.platePress)
            .accessibilityHint("Opens weight")
            chart(series, goal: presenter.goal)
        }
        // What it opens from is cut to its frame, which the line runs past.
        .padding(.horizontal, Spacing.l)
        .plateZoomSource(ProgressMetric.weight.id)
        .padding(.horizontal, -Spacing.l)
    }

    /// Off the screen's edges, as the line runs on past them.
    @ViewBuilder
    private func chart(_ series: ProgressSeries, goal: WeightGoal?) -> some View {
        if series.points.count > 1 {
            ProgressChart(series: series, figures: presenter.figures, goal: goal?.targetWeightKg)
                .frame(height: ChartHeight.regular)
                .padding(.horizontal, -Spacing.l)
                .accessibilityHidden(true)
        }
    }

    private var hiddenWeight: some View {
        Button { presenter.onPeekPressed() } label: {
            HStack {
                VStack(alignment: .leading, spacing: Spacing.xxs) {
                    Text("Weight").plateFont(.plateTitle)
                    Text("Hidden. Tap to see it.").plateFont(.detail).foregroundStyle(.inkSecondary)
                }
                Spacer()
                Image(systemName: Symbol.hidden).plateFont(.title).foregroundStyle(.inkSecondary)
            }
            .padding(Spacing.l)
            .plateSurface()
        }
        .buttonStyle(.platePress)
    }

    private func heading(_ title: String, _ detail: String) -> some View {
        VStack(alignment: .leading, spacing: Spacing.xs) {
            Text(verbatim: title).plateFont(.footFigure).accessibilityAddTraits(.isHeader)
            Text(verbatim: detail).plateFont(.body).foregroundStyle(.inkSecondary)
        }
        .fixedSize(horizontal: false, vertical: true)
    }

    // MARK: - What there is to say

    @ViewBuilder
    private func notes(_ tab: ProgressTab) -> some View {
        if let since = presenter.breakSince {
            ProgressNote(
                symbol: Symbol.pause,
                title: String(localized: "Paused since \(since.formatted(.dateTime.month(.wide).day()))"),
                detail: String(localized: "Food and expenditure wait while you take a break from logging.")
            )
        }
        if case .weight(let series, let state) = tab.lead, !presenter.isWeightHidden || presenter.isPeeking {
            if state == .wrongWay, let goal = presenter.goal {
                ProgressNote(
                    title: goal.isLosing ? String(localized: "Your weight is going up") : String(localized: "Your weight is going down"),
                    detail: goal.isLosing ? String(localized: "and your goal is to lose.") : String(localized: "and your goal is to gain."),
                    method: .realChange,
                    isWarning: true
                )
            }
            if state == .back, let gap = series.gap, let change = series.change {
                ProgressNote(
                    title: String(localized: "\(days(gap)) days away"),
                    detail: String(localized: "\(presenter.figures.change(change, .bodyWeight)) \(presenter.figures.label(.bodyWeight)) in all. The gray part has no weigh-ins, so nothing is drawn as fact there.")
                )
            }
        }
    }

    private func days(_ gap: ClosedRange<Date>) -> Int {
        Calendar.current.dateComponents([.day], from: gap.lowerBound, to: gap.upperBound).day ?? 0
    }

    // MARK: - The plates

    @ViewBuilder
    private func plates(_ tab: ProgressTab) -> some View {
        if !tab.big.isEmpty {
            PlateGrid {
                ForEach(Array(tab.big.enumerated()), id: \.element.id) { index, series in
                    plate(series, isBig: true).settles(index)
                }
            }
        }
        if !tab.small.isEmpty {
            PlateGrid(columns: ProgressTab.smallPlaces) {
                ForEach(Array(tab.small.enumerated()), id: \.element.id) { index, series in
                    plate(series, isBig: false).settles(index + tab.big.count)
                }
            }
        }
    }

    private func plate(_ series: ProgressSeries, isBig: Bool) -> some View {
        let text = ProgressPlateText(series, figures: presenter.figures, isBig: isBig)
        var isWaiting: Bool { if case .needs = series.verdict { return true } else { return false } }
        return PlateCard(
            title: series.name,
            figure: text.figure,
            unit: text.unit,
            detail: text.detail,
            surface: isWaiting ? .missing : .surface,
            zoomID: series.metric.id,
            action: { presenter.onMetricPressed(series.metric, from: namespace) },
            chart: {
                if isBig, series.points.count > 1 {
                    ProgressSpark(series: series).frame(height: ChartHeight.spark)
                }
            }
        )
    }

    private func starters(_ starters: [ProgressTab.Starter]) -> some View {
        PlateGrid {
            ForEach(starters) { starter in
                AddPlate(title: starter.title, detail: starter.detail, symbol: starter.symbol) {
                    presenter.onStarterPressed(starter)
                }
            }
        }
    }

    private var everything: some View {
        Button("Everything You Track") { presenter.onEverythingPressed() }
            .buttonStyle(.plateQuietWide)
    }

    // MARK: - The foot

    @ViewBuilder
    private func foot(_ tab: ProgressTab) -> some View {
        switch tab.lead {
        case .reached:
            primary(String(localized: "Pick What's Next"), Symbol.goal) { presenter.onPickGoalPressed() }
        case _ where presenter.breakSince != nil:
            primary(String(localized: "Start Logging Again"), Symbol.start) { presenter.onStartLoggingAgainPressed() }
        case .weight(_, .wrongWay):
            primary(String(localized: "Look at Your Target"), Symbol.goal) { presenter.onLookAtTargetPressed() }
        case .lifts:
            primary(String(localized: "Start Workout"), Symbol.start) { presenter.onStarterPressed(.train) }
        case .weight, .nothing:
            HStack(spacing: Spacing.s) {
                primary(String(localized: "Weigh In"), Symbol.add) { presenter.onWeighInPressed() }
                Button("Measure", systemImage: Symbol.measurement) { presenter.onMeasurePressed() }
                    .buttonStyle(.plateRound)
                    .leftOutWhenFolded()
                Button("Take a Photo", systemImage: Symbol.camera) { presenter.onPhotosPressed() }
                    .buttonStyle(.plateRound)
                    .leftOutWhenFolded()
            }
        }
    }

    private func primary(_ title: String, _ symbol: String, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            HStack(spacing: Spacing.s) {
                Image(systemName: symbol)
                Text(verbatim: title)
            }
        }
        .buttonStyle(.platePrimaryStage)
    }

    // MARK: - Toolbar

    @ToolbarContentBuilder
    private var toolbarContent: some ToolbarContent {
        AskCoachToolbarItem { presenter.onAskCoachPressed() }
        ToolbarSpacer(.fixed, placement: .topBarTrailing)
        ToolbarItem(placement: .topBarTrailing) {
            Menu {
                Button("Weekly Review", systemImage: Symbol.week) { presenter.onWeeklyReviewPressed() }
                Button(presenter.isWeightHidden ? "Show My Weight" : "Hide My Weight", systemImage: presenter.isWeightHidden ? Symbol.shown : Symbol.hidden) {
                    presenter.onHideWeightPressed()
                }
            } label: {
                Image(systemName: Symbol.more)
            }
            .accessibilityLabel("More")
        }
        ToolbarSpacer(.fixed, placement: .topBarTrailing)
        ToolbarItem(placement: .topBarTrailing) {
            ProfileButton(
                action: { presenter.onProfilePressed(transitionId: profileTransitionId, namespace: namespace) },
                imageUrl: presenter.userImageUrl
            )
            .matchedTransitionSource(id: profileTransitionId, in: namespace)
        }
    }
}

extension ProgressTab.Starter {
    var title: String {
        switch self {
        case .weighIn: return String(localized: "Weigh In")
        case .train: return String(localized: "Train")
        case .food: return String(localized: "Log a Day of Food")
        case .measure: return String(localized: "Measure")
        case .photo: return String(localized: "Take a Photo")
        case .health: return String(localized: "Connect Health")
        }
    }

    var detail: String {
        switch self {
        case .weighIn: return String(localized: "a change after 2")
        case .train: return String(localized: "your lifts after 2 workouts")
        case .food: return String(localized: "averages from the first day")
        case .measure: return String(localized: "your waist is a good first")
        case .photo: return String(localized: "only you can see it")
        case .health: return String(localized: "steps, and old weigh-ins")
        }
    }

    var symbol: String {
        switch self {
        case .weighIn: return Symbol.scaleWeight
        case .train: return Symbol.workout
        case .food: return Symbol.meal
        case .measure: return Symbol.measurement
        case .photo: return Symbol.camera
        case .health: return Symbol.health
        }
    }
}

extension CoreBuilder {

    func analyticsView(delegate: AnalyticsDelegate, router: AnyRouter) -> some View {
        AnalyticsView(
            presenter: AnalyticsPresenter(
                interactor: interactor,
                router: CoreRouter(router: router, builder: self)
            ),
            delegate: delegate
        )
    }
}

#Preview {
    let container = DevPreview.shared.container()
    let builder = CoreBuilder(interactor: CoreInteractor(container: container))
    RouterView { router in
        builder.analyticsView(delegate: AnalyticsDelegate(), router: router)
    }
}
