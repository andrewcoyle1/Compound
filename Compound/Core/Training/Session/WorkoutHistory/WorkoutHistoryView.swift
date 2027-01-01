//
//  WorkoutHistoryView.swift
//  Compound
//
//  Created by Andrew Coyle
//

import SwiftUI

struct WorkoutHistoryDelegate {
    let onSessionSelectionChanged: ((WorkoutSessionModel) -> Void)?
}

/// Past workouts: a month at a time, trained days marked, with what each came to under it.
struct WorkoutHistoryView: View {
    @Environment(\.layoutMode) private var layoutMode

    @State var presenter: WorkoutHistoryPresenter
    @State var runs: PastRunsPresenter
    @State private var missed: MissedChoice?

    private let columns = Array(repeating: GridItem(.flexible(), spacing: Spacing.xs), count: 7)

    /// Added once its sheet is away, so that the workout never opens under it.
    private struct MissedChoice {
        let last: WorkoutSessionModel
        let start: Date
        let isFilled: Bool
    }

    var body: some View {
        Group {
            if presenter.tab == .runs {
                pastRuns
            } else if presenter.workoutSessions.isEmpty {
                if presenter.isLoading { ProgressView().controlSize(.large) } else { emptyState }
            } else {
                history
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .safeAreaInset(edge: .top, spacing: 0) {
            if runs.isOffered {
                SegmentPills(options: WorkoutHistoryPresenter.Tab.allCases, selection: $presenter.tab, title: \.title)
                    .padding(.horizontal, Spacing.l)
                    .padding(.vertical, Spacing.xs)
                    .background(Color.canvas)
            }
        }
        .background(Color.canvas)
        .navigationTitle("Past Workouts")
        .navigationBarTitleDisplayMode(.inline)
        .sheet(isPresented: $presenter.isAddingMissed, onDismiss: addMissed) {
            MissedWorkoutSheet(workouts: presenter.usualWorkouts, start: presenter.missedStart) { last, start, isFilled in
                missed = MissedChoice(last: last, start: start, isFilled: isFilled)
                presenter.isAddingMissed = false
            }
        }
        .sheet(item: $presenter.openPair) { WorkoutPairSheet(presenter: presenter, pair: $0) }
        .sheet(isPresented: $presenter.isShowingDeleted) { DeletedWorkoutsSheet(presenter: presenter) }
        .sheet(isPresented: $runs.isShowingWhoSees) { RunsWhoSeesSheet() }
        // Read once the tab is opened, and again when Health is connected.
        .task(id: presenter.tab == .runs && runs.isConnected) {
            if presenter.tab == .runs { await runs.follow() }
        }
        .onAppear { presenter.onViewAppear() }
        .onDisappear { presenter.onViewDisappear() }
    }

    private func addMissed() {
        guard let choice = missed else { return }
        missed = nil
        Task { await presenter.onMissedPicked(choice.last, at: choice.start, isFilled: choice.isFilled) }
    }

    private var emptyState: some View {
        ScrollView {
            VStack(spacing: PlateMetrics.gap) {
                EmptyPlate(
                    title: String(localized: "No Workout History"),
                    detail: String(localized: "Complete your first workout to see it here."),
                    actionTitle: String(localized: "Reload"),
                    scene: .bar
                ) { presenter.onReloadPressed() }
                if !presenter.deleted.isEmpty { deletedButton }
            }
            .padding(.horizontal, Spacing.l)
            .padding(.vertical, Spacing.s)
        }
        .scrollBounceBehavior(.basedOnSize)
    }

    private var history: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: Spacing.m) {
                if presenter.searchText.isEmpty {
                    if let pair = presenter.pair { pairPlate(pair) }
                    monthPicker
                    calendar
                }
                ForEach(presenter.listed) { row($0) }
                if presenter.listed.isEmpty {
                    Text(presenter.searchText.isEmpty ? "No workouts this month" : "Nothing matches")
                        .plateFont(.body)
                        .foregroundStyle(.inkSecondary)
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, Spacing.l)
                }
                if presenter.searchText.isEmpty, !presenter.deleted.isEmpty { deletedButton }
            }
            .padding(.horizontal, Spacing.l)
            .padding(.vertical, Spacing.s)
        }
        .scrollIndicators(.hidden)
        .foregroundStyle(.inkPrimary)
        .scrollDismissesKeyboard(.interactively)
        .footCard(foldsBesideTab: true) {
            HistoryFoot(searchText: $presenter.searchText) { presenter.onAddMissedPressed() }
        }
    }

    private func pairPlate(_ pair: WorkoutPair) -> some View {
        Button { presenter.onPairPressed(pair) } label: {
            ProgressNote(
                symbol: Symbol.question,
                title: presenter.pairTitle(pair),
                detail: "\(presenter.detail(of: pair.first)). \(presenter.pairDetail(pair))"
            )
        }
        .buttonStyle(.platePress)
    }

    private var deletedButton: some View {
        Button("\(presenter.deleted.count) deleted workouts", systemImage: Symbol.undo) { presenter.onDeletedPressed() }
            .buttonStyle(.plateQuietWide)
    }

    // MARK: - Runs and rides

    private var pastRuns: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: Spacing.m) {
                if runs.stage == .list {
                    monthPicker
                    PastRunsList(presenter: runs, month: presenter.month.start, onAddLift: addLift)
                } else {
                    PastRunsState(presenter: runs)
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(.horizontal, Spacing.l)
            .padding(.vertical, Spacing.s)
        }
        .scrollIndicators(.hidden)
        .scrollBounceBehavior(.basedOnSize)
        .foregroundStyle(.inkPrimary)
        .footActions {
            if runs.stage == .connect {
                Button("Use Apple Health") { Task { await runs.onConnectPressed() } }
                    .buttonStyle(.platePrimaryWide)
                    .disabled(runs.isConnecting)
            }
        }
    }

    /// Filled in from a usual workout, so there has to be one.
    private var addLift: ((Date) -> Void)? {
        guard !presenter.usualWorkouts.isEmpty else { return nil }
        return { presenter.onAddMissedPressed(start: $0) }
    }

    // MARK: - The month

    private var monthPicker: some View {
        HStack {
            Button("Month Before", systemImage: Symbol.back) { presenter.onMonthPressed(by: -1) }
                .buttonStyle(.plateRoundOnCanvas)
            Text(presenter.month.start, format: .dateTime.month(.wide).year())
                .plateFont(.plateTitle)
                .frame(maxWidth: .infinity)
            Button("Month After", systemImage: "chevron.right") { presenter.onMonthPressed(by: 1) }
                .buttonStyle(.plateRoundOnCanvas)
                .disabled(presenter.isThisMonth)
        }
    }

    private var calendar: some View {
        let trained = presenter.trainedDays
        return LazyVGrid(columns: columns, spacing: Spacing.xs) {
            ForEach(Array(presenter.weekdays.enumerated()), id: \.offset) { _, name in
                Text(verbatim: name).plateFont(.noteStrong).foregroundStyle(.inkSecondary)
            }
            .accessibilityHidden(true)
            ForEach(0..<presenter.month.leading, id: \.self) { _ in
                Color.clear.accessibilityHidden(true)
            }
            ForEach(presenter.month.days, id: \.self) { day($0, isTrained: trained.contains($0)) }
        }
        // Seven share the width, so a day's number can only grow so far.
        .dynamicTypeSize(...DynamicTypeSize.xxLarge)
    }

    private func day(_ day: Date, isTrained: Bool) -> some View {
        Button { presenter.onDayPressed(day) } label: {
            Text(day, format: .dateTime.day())
                .plateFont(isTrained ? .detailStrong : .detail)
                .foregroundStyle(isTrained ? .inkPrimary : .inkSecondary)
                .opacity(presenter.isAhead(day) ? PlateMetrics.leftOut : 1)
                .frame(maxWidth: .infinity, minHeight: PlateMetrics.target)
                .plateSurface(isTrained ? .done : .surface, isRinged: presenter.isToday(day), radius: Radius.m)
        }
        .buttonStyle(.platePress)
        .disabled(!isTrained)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(Text(day, format: .dateTime.weekday(.wide).month(.wide).day()))
        .accessibilityValue(isTrained ? Text("Trained") : Text("Nothing logged"))
        .accessibilityAddTraits(isTrained ? .isButton : [])
        .accessibilityHidden(presenter.isAhead(day))
    }

    // MARK: - A line

    private func row(_ session: WorkoutSessionModel) -> some View {
        Button { presenter.onWorkoutSessionPressed(session: session, layoutMode: layoutMode) } label: {
            AdaptiveStack(spacing: Spacing.s) {
                VStack(alignment: .leading, spacing: 0) {
                    Text(verbatim: session.name).plateFont(.plateTitle).multilineTextAlignment(.leading)
                    Text(verbatim: presenter.detail(of: session)).plateFont(.note).foregroundStyle(.inkSecondary)
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                if session.isShort == true { Chip("Short (workout)") }
                Text(verbatim: presenter.figure(of: session)).plateFont(.figureSmall)
            }
            .padding(PlateMetrics.padding)
            .plateSurface()
            .accessibilityElement(children: .combine)
        }
        .buttonStyle(.platePress)
    }
}

/// Finding one and adding one. Folded, adding is the round button beside the search.
private struct HistoryFoot: View {
    @Binding var searchText: String
    let onAdd: () -> Void

    @Environment(\.foldedFootHeight) private var foldedHeight

    var body: some View {
        VStack(spacing: Spacing.m) {
            HStack(spacing: Spacing.s) {
                SearchFoot(prompt: String(localized: "Workout or exercise"), text: $searchText)
                if foldedHeight != nil {
                    Button("Add One You Missed", systemImage: Symbol.add, action: onAdd)
                        .buttonStyle(PlateRoundStyle(isMain: true))
                        .insetWhenFolded()
                        .transition(.opacity)
                }
            }
            Button("Add One You Missed", systemImage: Symbol.add, action: onAdd)
                .buttonStyle(.platePrimaryWide)
                .leftOutWhenFolded()
        }
    }
}

extension CoreBuilder {
    func workoutHistoryView(router: AnyRouter) -> some View {
        WorkoutHistoryView(
            presenter: WorkoutHistoryPresenter(
                interactor: interactor,
                router: CoreRouter(router: router, builder: self)
            ),
            runs: PastRunsPresenter(interactor: interactor, router: CoreRouter(router: router, builder: self))
        )
    }
}

extension CoreRouter {
    /// Browsing, so a push on the Training tab's stack; the system Back button closes it.
    func showWorkoutHistoryView() {
        router.showScreen(.push) { router in
            builder.workoutHistoryView(router: router)
        }
    }
}

#Preview("Functioning") {
    let container = DevPreview.shared.container()
    let interactor = CoreInteractor(container: container)
    let builder = CoreBuilder(interactor: interactor)
    RouterView { router in
        builder.workoutHistoryView(router: router)
    }
}

#Preview("No Data") {
    let container = DevPreview.shared.container()
    let userWorkoutSessionSyncEngine = CollectionSyncEngine<WorkoutSessionModel>(
        remote: MockRemoteCollectionService(collection: []),
        managerKey: Keys.userWorkoutSessionManagerKey
    )
    let followingWorkoutSessionSyncEngine = CollectionGroupSyncEngine<WorkoutSessionModel>(
        remote: MockRemoteCollectionGroupService(collection: []),
        managerKey: Keys.followingWorkoutSessionsManagerKey
    )

    let activeWorkoutSessionPersistence = FileManagerDocumentPersistence<WorkoutSessionModel>()
    let mockLikeService = MockWorkoutSessionLikeService()
    container.register(
        WorkoutSessionManager.self,
        service: WorkoutSessionManager(
            likeService: mockLikeService,
            activeWorkoutSessionPersistence: activeWorkoutSessionPersistence,
            userWorkoutSessionSyncEngine: userWorkoutSessionSyncEngine,
            followingWorkoutSessionSyncEngine: followingWorkoutSessionSyncEngine
        )
    )
    let builder = CoreBuilder(interactor: CoreInteractor(container: container))
    return RouterView { router in
        builder.workoutHistoryView(router: router)
    }

}
