//
//  WorkoutTrackerView.swift
//  Compound
//
//  Created by Andrew Coyle on 23/09/2025.
//
//  The active workout, one thing at a time: the next set's figures, or the rest and what follows it.
//  The button at the foot always logs the next set, and nothing on the screen moves on by itself.
//

import SwiftUI

struct WorkoutTrackerView: View {

    @Environment(\.scenePhase) private var scenePhase
    @Environment(\.undoManager) private var undoManager
    @Environment(\.dynamicTypeSize) var dynamicTypeSize
    @Environment(\.openURL) var openURL

    @State var presenter: WorkoutTrackerPresenter
    /// The actions an exercise and a set have wherever they are shown: swapping, targets, equipment,
    /// notes and units; a set's type, its drops, its rest and its deletion.
    @State var exerciseActions: ExerciseTrackerPresenter
    @State var setActions: SetTrackerRowPresenter
    /// What a sheet's choice does once the sheet is away, so that one never opens over another.
    @State var afterSheet: (@MainActor () -> Void)?
    /// VoiceOver's cursor on the bottom button, put back after its action changes the screen
    /// (a11y.md C1).
    @AccessibilityFocusState var isPrimaryCTAFocused: Bool

    var body: some View {
        VStack(spacing: Spacing.s) {
            top
            stage
        }
        .padding(.horizontal, Spacing.l)
        .frame(maxWidth: ContentWidth.readable)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .safeAreaInset(edge: .bottom, spacing: 0) { foot }
        .background { backdrop }
        .toolbarVisibility(.hidden, for: .navigationBar)
        .navigationTitle(presenter.workoutSession.name)
        .reducedMotionAnimation(.plate, value: presenter.moment)
        .sheet(item: $presenter.stage.sheet, onDismiss: runAfterSheet) { sheet in sheetContent(sheet) }
        // Shake to undo corrects the sets while the tracker is up.
        .onAppear { presenter.onUndoManagerChanged(undoManager) }
        .onDisappear { presenter.onUndoManagerChanged(nil) }
        // A two-finger double tap does what the button does from anywhere on the screen, and the
        // scrub gesture minimises, as the chevron does (a11y.md M2).
        .accessibilityAction(.magicTap) { presenter.onPrimarySlotPressed() }
        .accessibilityAction(.escape) { presenter.onMinimizePressed() }
        .onChange(of: presenter.primarySlot) { _, action in
            presenter.onPrimarySlotChanged(action)
        }
        .onChange(of: presenter.canQuickFinish) { _, isAvailable in
            presenter.onQuickFinishAvailabilityChanged(isAvailable)
        }
        // Told to VoiceOver as they happen (a11y.md S1): a log, from here or the Lock Screen, and
        // another exercise opening.
        .onChange(of: presenter.latestLogMark) { oldMark, newMark in
            presenter.onLatestLogChanged(from: oldMark, to: newMark)
        }
        .onChange(of: presenter.currentExercise?.id) { oldId, newId in
            presenter.onCurrentExerciseChanged(from: oldId, to: newId)
        }
        .task { await presenter.observeRestCompletions() }
        .task { await presenter.onAppear() }
        .onAppear { presenter.onViewAppear() }
        .onDisappear { presenter.onViewDisappear() }
        .onChange(of: scenePhase) { oldPhase, newPhase in
            presenter.onScenePhaseChange(oldPhase: oldPhase, newPhase: newPhase)
        }
    }

    @ViewBuilder
    private var backdrop: some View {
        ZStack {
            Color.canvas.ignoresSafeArea()
            if presenter.moment == .holding, let hold = presenter.hold {
                HoldFill(startedAt: hold.startedAt, aim: presenter.nextSet?.set.durationSec)
            }
        }
    }

    private func runAfterSheet() {
        let action = afterSheet
        afterSheet = nil
        action?()
    }
}

extension CoreBuilder {
    func workoutTrackerView(router: AnyRouter) throws -> some View {
        let coreRouter = CoreRouter(router: router, builder: self)
        return WorkoutTrackerView(
            presenter: try WorkoutTrackerPresenter(interactor: interactor, router: coreRouter),
            exerciseActions: ExerciseTrackerPresenter(interactor: interactor, router: coreRouter),
            setActions: SetTrackerRowPresenter(interactor: interactor, router: coreRouter)
        )
    }
}

extension CoreRouter {
    /// The screen id the tracker is presented under, so a second request can see it is up.
    static let workoutTrackerScreenId = "workout-tracker"

    /// Pushed on the tracker's own stack when the workout is finished, so the cover ends on what
    /// was done rather than closing and opening a second modal. The summary makes the one-time
    /// Strava offer itself, so the dialog lands over it.
    func showWorkoutSummary(session: WorkoutSessionModel) {
        router.showScreen(.push) { router in
            builder.workoutSessionDetailView(
                router: router,
                delegate: WorkoutSessionDetailDelegate(workoutSession: session, isWorkoutSummary: true)
            )
        }
    }

    /// Every way into the tracker comes through here: the Live Activity, the widget, Training,
    /// Search. A tap on the Live Activity while the tracker is already open must not stack a
    /// second tracker on it, and with no workout under way the builder throws, which used to
    /// present an empty cover with no way out.
    func showWorkoutTrackerView() {
        guard !router.activeScreens.allScreens.contains(where: { $0.id == Self.workoutTrackerScreenId }) else { return }
        guard builder.interactor.activeSession != nil else {
            showSimpleAlert(
                title: String(localized: "No Workout in Progress"),
                subtitle: String(localized: "Start a workout from Training.")
            )
            return
        }
        router.showScreen(.fullScreenCover, id: Self.workoutTrackerScreenId) { router in
            try? builder.workoutTrackerView(router: router)
        }
    }
}

#Preview {
    let container = DevPreview.shared.container()
    let interactor = CoreInteractor(container: container)
    let builder = CoreBuilder(interactor: interactor)
    RouterView { router in
        try? builder.workoutTrackerView(router: router)
    }
}
