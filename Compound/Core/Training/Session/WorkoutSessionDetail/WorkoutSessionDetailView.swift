//
//  WorkoutSessionDetailView.swift
//  Compound
//
//  Created by Andrew Coyle
//

import SwiftUI

struct WorkoutSessionDetailDelegate {
    let initialSession: WorkoutSessionModel
    /// Pushed inside the tracker's cover once the workout is finished. There is nothing to go
    /// Back to, so Back is hidden and Done closes the cover.
    let isWorkoutSummary: Bool

    init(workoutSession: WorkoutSessionModel, isWorkoutSummary: Bool = false) {
        self.initialSession = workoutSession
        self.isWorkoutSummary = isWorkoutSummary
    }
}

struct WorkoutSessionDetailView<AuthorHeader: View, ExerciseEditor: View>: View {

    @State var presenter: WorkoutSessionDetailPresenter
    @State private var session: WorkoutSessionModel
    /// Every exercise opens expanded for editing; these are the ones the user folded away.
    @State private var collapsedExerciseIds: Set<String> = []
    @Environment(\.openURL) private var openURL

    let delegate: WorkoutSessionDetailDelegate
    /// Somebody else's workout: what can be done with it. Nil on the reader's own.
    @State private var friend: WorkoutSessionRowPresenter?

    @ViewBuilder var authorHeader: (AuthorHeaderDelegate) -> AuthorHeader
    /// The workout tracker's exercise rows, shown while editing.
    @ViewBuilder var exerciseEditor: (ExerciseTrackerDelegate, _ isExpanded: Binding<Bool>) -> ExerciseEditor

    init(
        presenter: WorkoutSessionDetailPresenter,
        delegate: WorkoutSessionDetailDelegate,
        friend: WorkoutSessionRowPresenter? = nil,
        authorHeader: @escaping (AuthorHeaderDelegate) -> AuthorHeader,
        exerciseEditor: @escaping (ExerciseTrackerDelegate, Binding<Bool>) -> ExerciseEditor
    ) {
        self._presenter = State(initialValue: presenter)
        self._session = State(initialValue: delegate.initialSession)
        self.delegate = delegate
        self._friend = State(initialValue: friend)
        self.authorHeader = authorHeader
        self.exerciseEditor = exerciseEditor
    }

    private var isAuthor: Bool { presenter.isAuthor(sessionAuthorId: session.authorId) }

    var body: some View {
        Group {
            if presenter.isEditMode { editor } else { finished }
        }
        .navigationTitle(session.name)
        .navigationSubtitle(Text(verbatim: presenter.whenText(session: session)))
        .navigationBarTitleDisplayMode(.inline)
        .scrollIndicators(.hidden)
        .toolbar {
            toolbarContent
        }
        .sheet(item: $presenter.fixing.sheet, onDismiss: presenter.onFixSheetDismissed) { fixSheet($0) }
        // Back cannot be intercepted, so while editing it is hidden and the close button ends the
        // edit, asking first when anything changed.
        .navigationBarBackButtonHidden(delegate.isWorkoutSummary || presenter.isEditMode)
        .task {
            await presenter.loadAuthor(for: session)
        }
        .task {
            await presenter.onSummaryTask(session: delegate.initialSession)
        }
        .onAppear { presenter.onViewAppear(delegate: delegate) }
        .onDisappear { presenter.onViewDisappear(delegate: delegate) }
        .onChange(of: presenter.selectedExerciseModels) { _, newValue in
            guard !newValue.isEmpty else { return }
            presenter.onExercisesPicked(session: $session)
        }
    }

    // MARK: - Finished

    private var finished: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: Spacing.m) {
                if let author = presenter.author, !isAuthor {
                    authorHeader(AuthorHeaderDelegate(author: author, date: session.dateCreated))
                }
                FinishedTotal(
                    figure: presenter.volumeFigure(session: session),
                    unit: presenter.volumeUnit,
                    detail: presenter.totalDetail(session: session),
                    isNew: delegate.isWorkoutSummary
                )
                if presenter.looksLeftRunning(session) { leftRunningCard }
                if let slip = presenter.poundsSlip(in: session) { poundsCard(slip) }
                if delegate.isWorkoutSummary, let ended = presenter.blockEnded(by: session) {
                    BlockDoneCard(ended: ended, title: String(localized: "That was the last one")) { presenter.onEndedBlockPressed() }
                }
                if delegate.isWorkoutSummary, let milestone = presenter.milestone(of: session) { MilestoneEarned(milestone: milestone) }
                if let notes = presenter.shownNote(session.notes, sessionAuthorId: session.authorId) { noteCard(notes) }
                WorkedMuscles(shades: presenter.shades(of: session))
                PlateGrid {
                    ForEach(session.exercises) { exercise in plate(exercise) }
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(.horizontal, Spacing.l)
            .padding(.vertical, Spacing.s)
        }
        .foregroundStyle(.inkPrimary)
        .background(Color.canvas)
        .footCard(phase: presenter.fixing.done == nil, foldsBesideTab: true, staysWhole: presenter.fixing.done != nil) { foot }
    }

    private var leftRunningCard: some View {
        Button { presenter.onLeftRunningPressed() } label: {
            ProgressNote(
                symbol: Symbol.duration,
                title: String(localized: "\(WorkoutSessionDetailPresenter.lengthText(session.activeDuration ?? 0))?"),
                detail: String(localized: "It ran on after your last set. Tap to put the time right."),
                isWarning: true
            )
        }
        .buttonStyle(.platePress)
    }

    private func poundsCard(_ slip: PoundsSlip) -> some View {
        Button { presenter.onPoundsPressed() } label: {
            ProgressNote(
                symbol: Symbol.warning,
                title: String(localized: "Were These Pounds?"),
                detail: String(localized: "\(slip.exerciseName), \(Format.weight(kg: slip.typed, unit: .kilograms)). Tap to put it right."),
                isWarning: true
            )
        }
        .buttonStyle(.platePress)
    }

    private func noteCard(_ notes: String) -> some View {
        Button { presenter.onNotePressed() } label: { ProgressNote(symbol: Symbol.note, title: notes) }
            .buttonStyle(.platePress)
            .accessibilityHint("Changes the note")
    }

    private func plate(_ exercise: WorkoutExerciseModel) -> some View {
        FinishedExercisePlate(
            name: exercise.name,
            imageName: presenter.imageName(for: exercise),
            exerciseId: exercise.templateId,
            note: presenter.shownNote(exercise.notes, sessionAuthorId: session.authorId),
            rows: presenter.loggedSets(of: exercise).map { set in
                FinishedExercisePlate.Row(
                    id: set.id,
                    figures: presenter.shortFigures(set, of: exercise),
                    spoken: "\(presenter.setTitle(set, of: exercise)), \(presenter.spokenFigures(set, of: exercise))",
                    isWarmup: set.isWarmup,
                    isSubSet: set.isSubSet,
                    side: set.side == .both ? nil : set.side?.initial,
                    isFixed: presenter.fixing.done?.setId == set.id
                )
            },
            canFix: isAuthor,
            onSet: { id in
                if let set = exercise.sets.first(where: { $0.id == id }) { presenter.onSetPressed(set, in: exercise.id) }
            },
            onAction: { action in
                switch action {
                case .addSet: presenter.onForgottenSetPressed(session: session, exerciseId: exercise.id)
                case .wrongExercise: presenter.onWrongExercisePressed(exercise.id)
                case .note: presenter.onNotePressed(exerciseId: exercise.id)
                }
            }
        )
    }

    /// What the screen is for: closing the workout just finished, or doing this one again.
    private var foot: some View {
        VStack(spacing: Spacing.s) {
            if let friend {
                CheerFoot(workout: friend, firstName: presenter.author?.firstNameCalculated ?? "")
            } else if presenter.fixing.done != nil {
                Button("Fixed. Put It Back", systemImage: Symbol.undo) { presenter.onPutBackPressed(session: $session) }
                    .buttonStyle(.plateQuietWide)
                    .accessibilityIdentifier("SessionDetail.putBack")
            } else if delegate.isWorkoutSummary, presenter.canKeepPrivate {
                WhoSeesRow(isKeptPrivate: session.isKeptPrivate == true) { presenter.onWhoSeesPressed() }.leftOutWhenFolded()
            }
            if friend == nil, presenter.fixing.done == nil || delegate.isWorkoutSummary {
                HStack(spacing: Spacing.s) {
                    if delegate.isWorkoutSummary {
                        Button("Done", systemImage: Symbol.selected) { presenter.onDonePressed(session: session) }.buttonStyle(.platePrimaryWide)
                    } else {
                        Button("Do It Again", systemImage: Symbol.logAgain) { presenter.onDoItAgainPressed(session: session) }
                            .buttonStyle(.platePrimaryWide)
                            .disabled(presenter.templateToRepeat(session) == nil)
                    }
                    if isAuthor {
                        Button("Add a Forgotten Set", systemImage: Symbol.add) { presenter.onForgottenSetPressed(session: session) }
                            .buttonStyle(PlateRoundStyle(size: PlateMetrics.actionWide))
                            .leftOutWhenFolded()
                    }
                }
            }
        }
    }

    @ViewBuilder
    private func fixSheet(_ sheet: WorkoutFixSheet) -> some View {
        switch sheet {
        case .set: FixSetSheet(presenter: presenter, session: $session)
        case .forgotten: FixForgottenSheet(presenter: presenter, session: $session)
        case .exercise: FixExerciseSheet(presenter: presenter, session: $session)
        case .time:
            FixTimeSheet(
                name: session.name, start: session.dateCreated, duration: session.activeDuration ?? 0,
                weekMove: { presenter.weekMove(of: session, to: $0) },
                onSave: { presenter.onSaveTimePressed(start: $0, duration: $1, session: $session) }
            )
        case .leftRunning: FixLeftRunningSheet(presenter: presenter, session: $session)
        case .pounds: FixPoundsSheet(presenter: presenter, session: $session)
        case .note: FixNoteSheet(presenter: presenter, session: $session)
        case .whoSees: WhoSeesSheet(presenter: presenter, session: $session)
        case .delete: FixDeleteSheet(presenter: presenter, session: session, isEmpty: false)
        case .nothingLeft: FixDeleteSheet(presenter: presenter, session: session, isEmpty: true)
        }
    }

    // MARK: - Order, supersets and everything else

    /// What a tap on a number can't change: the order, supersets and every set's kind.
    private var editor: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: Spacing.m) {
                PlateRows {
                    TapRow(
                        title: String(localized: "Start Time"),
                        detail: session.dateCreated.formatted(date: .long, time: .shortened),
                        symbol: Symbol.calendar
                    ) { presenter.onEditStartTimePressed(session: $session) }
                    if let duration = session.activeDuration {
                        TapRow(
                            title: String(localized: "Duration"),
                            detail: Format.duration(duration),
                            symbol: Symbol.duration
                        ) { presenter.onEditDurationPressed(session: $session) }
                    }
                }
                TextPlate(title: "Workout notes", text: notes, prompt: "Add notes here...", lines: 1...8)
                Text("Exercises").plateFont(.title).accessibilityAddTraits(.isHeader).padding(.top, Spacing.s)
                ForEach($session.exercises) { $exercise in
                    exerciseEditor(editorDelegate(for: $exercise), isExpanded(exercise.id))
                }
                AddPlate(title: String(localized: "Add an Exercise")) { presenter.onAddExercisePressed() }
            }
            .padding(.horizontal, Spacing.l)
            .padding(.vertical, Spacing.s)
            .frame(maxWidth: ContentWidth.readable)
            .frame(maxWidth: .infinity)
        }
        .scrollDismissesKeyboard(.interactively)
        .foregroundStyle(.inkPrimary)
        .background(Color.canvas)
        .reducedMotionAnimation(.plate, value: session.exercises.map(\.id))
    }

    private func editorDelegate(for exercise: Binding<WorkoutExerciseModel>) -> ExerciseTrackerDelegate {
        let exerciseId = exercise.wrappedValue.id
        return ExerciseTrackerDelegate(
            exercise: exercise,
            lastExercise: nil,
            allWorkoutExercises: session.exercises,
            onSetSupersetGroup: { exerciseId, groupId in
                presenter.setSupersetGroupId(session: $session, groupId, forExerciseId: exerciseId)
            },
            onDeleteExercise: {
                presenter.deleteExercise(session: $session, id: exerciseId)
            },
            onMove: { places in
                presenter.moveExercise(session: $session, id: exerciseId, by: places)
            },
            onUpdateNote: { note in
                presenter.updateExerciseNotes(session: $session, note, exerciseId: exerciseId)
            }
        )
    }

    private func isExpanded(_ exerciseId: String) -> Binding<Bool> {
        Binding(
            get: { !collapsedExerciseIds.contains(exerciseId) },
            set: { isExpanded in
                if isExpanded {
                    collapsedExerciseIds.remove(exerciseId)
                } else {
                    collapsedExerciseIds.insert(exerciseId)
                }
            }
        )
    }

    @ToolbarContentBuilder
    private var toolbarContent: some ToolbarContent {

        if presenter.isEditMode {
            ToolbarItem(placement: .cancellationAction) {
                Button(role: .close) {
                    presenter.onEndEditingPressed(initialSession: delegate.initialSession, session: $session)
                }
            }
        }

        if presenter.isEditMode {
            ToolbarItem(placement: .confirmationAction) {
                Button(role: .confirm) {
                    Task { await presenter.saveChanges(initialSession: delegate.initialSession, session: $session) }
                }
                .accessibilityIdentifier("SessionDetail.save")
                .disabled(presenter.isLoading || !presenter.hasUnsavedChanges(session: delegate.initialSession, editedSession: session))
            }
        } else {
            ToolbarItem(placement: .topBarTrailing) { shareMenu }
            if isAuthor { ToolbarItem(placement: .topBarTrailing) { moreMenu } }
            if let friend, friend.canReport {
                ToolbarItem(placement: .topBarTrailing) {
                    Menu {
                        Button("Report…", systemImage: Symbol.report) { friend.onReportPressed() }
                    } label: {
                        Label("More", systemImage: Symbol.more)
                    }
                }
            }
        }
    }

    private var shareMenu: some View {
        Menu {
            ForEach(WorkoutShareCardView.Format.allCases, id: \.self) { format in
                Button(format.title) { presenter.onShareImagePressed(session: session, format: format) }
            }
            if let link = presenter.webLink(session: session) {
                // No icon, like the formats above it: a menu group has icons on all or none.
                Button("Copy Link") { presenter.onCopyLinkPressed(link, session: session) }
            }
        } label: {
            Label("Share Image", systemImage: Symbol.share)
        }
    }

    private var moreMenu: some View {
        Menu {
            Section {
                Button("When It Was", systemImage: Symbol.calendar) { presenter.onTimePressed() }
                Button(session.notes == nil ? "Add a Note" : "Change the Note", systemImage: Symbol.note) { presenter.onNotePressed() }
                if presenter.canKeepPrivate {
                    Button("Who Sees It", systemImage: session.isKeptPrivate == true ? Symbol.locked : Symbol.friends) { presenter.onWhoSeesPressed() }
                }
                Button("Order and Supersets", systemImage: Symbol.set) { presenter.enterEditMode(session: session) }
                    .accessibilityIdentifier("SessionDetail.edit")
            }
            if presenter.canAskCoach(session: session) {
                CoachEntry {
                    Button("Ask Coach About This Workout", systemImage: Symbol.coach) { presenter.onAskCoachPressed(session: session) }
                }
            }
            // Strava's brand guidelines ask for this wording on a link to an activity.
            if let url = presenter.stravaLink(session: session) {
                Button("View on Strava", systemImage: Symbol.openExternally) {
                    presenter.onViewOnStravaPressed(session: session)
                    openURL(url)
                }
            }
            Section {
                Button("Delete", systemImage: Symbol.delete, role: .destructive) { presenter.onDeleteAsked() }
            }
        } label: {
            Label("More", systemImage: Symbol.more)
        }
        .accessibilityIdentifier("SessionDetail.more")
    }

    private var notes: Binding<String> {
        Binding(
            get: { session.notes ?? "" },
            set: { session.notes = $0.isEmpty ? nil : $0 }
        )
    }
}

extension CoreBuilder {
    func workoutSessionDetailView(router: AnyRouter, delegate: WorkoutSessionDetailDelegate) -> some View {
        let coreRouter = CoreRouter(router: router, builder: self)
        let session = delegate.initialSession
        // An unknown author is only an id here: nothing under the workout needs their name.
        let author = interactor.followingUsers.first { $0.userId == session.authorId } ?? UserModel(userId: session.authorId)
        let friend = session.authorId == interactor.currentUser?.userId
            ? nil
            : WorkoutSessionRowPresenter(interactor: interactor, router: coreRouter, delegate: WorkoutSessionRowDelegate(session: session, author: author))
        return WorkoutSessionDetailView(
            presenter: WorkoutSessionDetailPresenter(
                interactor: interactor,
                router: coreRouter,
                isWorkoutSummary: delegate.isWorkoutSummary
            ),
            delegate: delegate,
            friend: friend,
            authorHeader: { delegate in
                self.authorHeaderView(router: router, delegate: delegate)
            },
            exerciseEditor: { delegate, isExpanded in
                self.exerciseEditorView(router: router, delegate: delegate, isExpanded: isExpanded)
            }
        )
    }
}

extension CoreRouter {
    func showWorkoutSessionDetailView(delegate: WorkoutSessionDetailDelegate) {
        router.showScreen(.push) { router in
            builder.workoutSessionDetailView(router: router, delegate: delegate)
        }
    }

    /// The session with its comments already open on top, for a comment or mention notification.
    /// One `showScreens` call so the comments sheet is presented from the pushed detail's router,
    /// not from the screen that asked.
    func showWorkoutSessionThread(delegate: WorkoutSessionDetailDelegate) {
        router.showScreens(destinations: [
            AnyDestination(segue: .push) { router in
                builder.workoutSessionDetailView(router: router, delegate: delegate)
            },
            AnyDestination(segue: .sheet) { router in
                builder.commentsView(router: router, delegate: CommentsDelegate(session: delegate.initialSession))
            }
        ])
    }
}

#Preview {
    let container = DevPreview.shared.container()
    let interactor = CoreInteractor(container: container)
    let builder = CoreBuilder(interactor: interactor)
    let delegate = WorkoutSessionDetailDelegate(workoutSession: .mock)
    RouterView { router in
        builder.workoutSessionDetailView(router: router, delegate: delegate)
    }

}
