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
            if presenter.workoutSessions.isEmpty {
                if presenter.isLoading { ProgressView().controlSize(.large) } else { emptyState }
            } else {
                history
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(Color.canvas)
        .navigationTitle("Past Workouts")
        .navigationBarTitleDisplayMode(.inline)
        .sheet(isPresented: $presenter.isAddingMissed, onDismiss: addMissed) {
            MissedWorkoutSheet(workouts: presenter.usualWorkouts) { last, start, isFilled in
                missed = MissedChoice(last: last, start: start, isFilled: isFilled)
                presenter.isAddingMissed = false
            }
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
        ContentUnavailableView {
            Label("No Workout History", systemImage: Symbol.history)
        } description: {
            Text("Complete your first workout to see it here.")
        } actions: {
            Button("Reload") { presenter.onReloadPressed() }.buttonStyle(.bordered)
        }
    }

    private var history: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: Spacing.m) {
                if presenter.searchText.isEmpty {
                    monthPicker
                    calendar
                }
                ForEach(presenter.listed) { item in row(item) }
                if presenter.listed.isEmpty {
                    Text(presenter.searchText.isEmpty ? "No workouts this month" : "Nothing matches")
                        .plateFont(.body)
                        .foregroundStyle(.inkSecondary)
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, Spacing.l)
                }
            }
            .padding(.horizontal, Spacing.l)
            .padding(.vertical, Spacing.s)
        }
        .scrollIndicators(.hidden)
        .foregroundStyle(.inkPrimary)
        .searchable(text: $presenter.searchText, prompt: Text("Workout or exercise"))
        .footAction(String(localized: "Add One You Missed"), symbol: Symbol.add) { presenter.onAddMissedPressed() }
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

    @ViewBuilder
    private func row(_ item: PastWorkout) -> some View {
        switch item {
        case .workout(let session):
            Button { presenter.onWorkoutSessionPressed(session: session, layoutMode: layoutMode) } label: { line(item, symbol: nil) }
                .buttonStyle(.platePress)
        case .strava(let activity):
            if let url = activity.stravaURL {
                // Strava's brand guidelines ask for this wording on a link to an activity.
                Link(destination: url) { line(item, symbol: Symbol.openExternally) }
                    .buttonStyle(.platePress)
                    .accessibilityHint("View on Strava")
            }
        }
    }

    private func line(_ item: PastWorkout, symbol: String?) -> some View {
        AdaptiveStack(spacing: Spacing.s) {
            VStack(alignment: .leading, spacing: 0) {
                Text(verbatim: item.name).plateFont(.plateTitle).multilineTextAlignment(.leading)
                Text(verbatim: presenter.detail(of: item)).plateFont(.note).foregroundStyle(.inkSecondary)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            HStack(spacing: Spacing.s) {
                Text(verbatim: presenter.figure(of: item)).plateFont(.figureSmall)
                if let symbol { Image(systemName: symbol).plateFont(.detail).foregroundStyle(.inkSecondary) }
            }
        }
        .padding(PlateMetrics.padding)
        .plateSurface()
        .accessibilityElement(children: .combine)
    }
}

extension CoreBuilder {
    func workoutHistoryView(router: AnyRouter) -> some View {
        WorkoutHistoryView(
            presenter: WorkoutHistoryPresenter(
                interactor: interactor,
                router: CoreRouter(router: router, builder: self)
            )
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
