//
//  PlanView.swift
//  Compound
//

import SwiftUI

/// Opens the editor on a plan being made. Nothing of it is saved yet.
struct MesocycleDesignDelegate {
    var plan: Mesocycle
    /// Resumes onboarding once it is started.
    var onComplete: (@Sendable () -> Void)?
    /// The first page of its sheet, which then needs a way to close.
    var isFirst = false
    /// Set when it is a block for a program, which takes it from here once it is saved.
    var onMade: (@MainActor (Mesocycle) -> Void)?

    /// One day to start from, and no name until there is something to name it after.
    static func empty(authorId: String, onComplete: (@Sendable () -> Void)? = nil) -> MesocycleDesignDelegate {
        MesocycleDesignDelegate(
            plan: Mesocycle(
                authorId: authorId, name: "", icon: PlanLook.icon, colour: PlanLook.firstHex,
                workoutTemplates: [WorkoutTemplateModel(authorId: authorId, name: PlanDayNames.rest)]
            ),
            onComplete: onComplete
        )
    }
}

/// Opens the editor on a saved plan.
struct EditMesocycleDelegate {
    var mesocycle: Mesocycle
    /// The program it was opened from, and its place there.
    var macrocycle: Macrocycle?
    var place: Int?
    /// Set for the page of a program of one block, which ends once there is another.
    var onBlockAdded: (@MainActor (ProgramChange) -> Void)?
}

/// A plan: its workouts in order, how many rounds, and what it comes to. A change lands on its plate, and
/// nothing is saved until Save.
struct PlanView: View {
    @State var presenter: PlanPresenter
    var isFirst = false

    private var editor: PlanEditor { presenter.editor }

    var body: some View {
        PlanPage(title: "", subtitle: "") {
            NameTitle(
                name: editor.displayName,
                subtitle: presenter.subtitle,
                isEditing: $presenter.isNaming,
                onInfo: presenter.isPage ? { presenter.onInfoPressed() } : nil,
                onRename: { name in Task { await presenter.onRenamed(name) } }
            )
            if let saved = editor.lastSave {
                PlanSavedCard(changes: saved.changes, detail: String(localized: "from your next workout on"), isBusy: editor.isSaving) {
                    Task { await presenter.onUndoSavePressed() }
                }
            } else if let waiting = presenter.waitingText {
                waitingCard(waiting)
            }
            days
            rounds
            if presenter.movingId == nil { PlanTwinRows(editor: editor) }
            if let gaps = presenter.gapsText {
                ChoiceRow(title: gaps, detail: String(localized: "see what each muscle gets"), symbol: Symbol.muscleGroup, isPicked: false) {
                    presenter.onGapsPressed()
                }
            }
            if presenter.isPage, presenter.movingId == nil {
                AddRow(title: String(localized: "Add a Block After It")) { presenter.onAddBlockPressed() }
                    .accessibilityIdentifier("Program.addBlock")
            }
            if editor.lastSave != nil {
                ProgressNote(
                    symbol: Symbol.history,
                    title: String(localized: "You can go back for 30 days"),
                    detail: String(localized: "Undo is here until you leave. After that, the way it was is under the … button.")
                )
            }
        }
        .toolbar { toolbar }
        .scrollDismissesKeyboard(.interactively)
        .footCard(phase: footPhase, foldsBesideTab: true, staysWhole: footStaysWhole) { foot }
        .reducedMotionAnimation(.plate, value: editor.plan.workoutTemplates.map(\.id))
        .onAppear { presenter.onViewAppear() }
        .onDisappear { presenter.onViewDisappear() }
    }

    // MARK: - Changes left before

    private func waitingCard(_ text: String) -> some View {
        VStack(alignment: .leading, spacing: Spacing.s) {
            Text("\(editor.changes.count) changes are waiting").plateFont(.title).accessibilityAddTraits(.isHeader)
            Text(verbatim: text).plateFont(.detail).foregroundStyle(.inkSecondary)
            AdaptiveStack(spacing: Spacing.s) {
                Button("See Them", systemImage: Symbol.set) { presenter.onChangesPressed() }
                Button("Drop Them", systemImage: Symbol.delete, role: .destructive) { presenter.onDropPressed() }
            }
            .buttonStyle(PlateQuietStyle(isWide: true))
            .padding(.top, Spacing.xs)
        }
        .padding(Spacing.l)
        .frame(maxWidth: .infinity, alignment: .leading)
        .plateSurface()
    }

    // MARK: - Its workouts

    private var days: some View {
        PlateGrid {
            ForEach(Array(editor.plan.workoutTemplates.enumerated()), id: \.element.id) { index, day in
                plate(day, place: index + 1)
                    .contextMenu { menu(day) }
                    .movesByDragging(day.id) { presenter.onDropped($0, on: day) }
            }
            if presenter.movingId == nil {
                ForEach(presenter.takenOut) { day in
                    PutBackPlate(name: day.name) { presenter.onPutBackPressed(day) }
                }
                AddPlate(title: String(localized: "Add a Workout")) { presenter.onAddPressed() }
                    .accessibilityIdentifier("ProgramDesign.addWorkout")
            }
        }
    }

    private func plate(_ day: WorkoutTemplateModel, place: Int) -> some View {
        let isMoving = presenter.movingId == day.id
        return Button { presenter.onDayPressed(day) } label: {
            if day.exercises.isEmpty, !isMoving {
                rest(day, place: presenter.movingId == nil ? nil : place)
            } else {
                ArtPlate(
                    title: day.name,
                    figure: day.exercises.isEmpty ? nil : editor.sets(in: day).formatted(),
                    unit: editor.minutes(day).map { String(localized: "sets, \($0)") },
                    detail: presenter.detail(day),
                    imageName: day.picture.imageName,
                    focus: day.picture.focus,
                    surface: isMoving ? .picked : .surface,
                    place: presenter.movingId == nil ? nil : place
                )
            }
        }
        .buttonStyle(.platePress)
        .accessibilityAddTraits(isMoving ? .isSelected : [])
        .accessibilityIdentifier("ProgramDesign.day.\(place)")
    }

    private func rest(_ day: WorkoutTemplateModel, place: Int?) -> some View {
        VStack(spacing: Spacing.xs) {
            Image(systemName: Symbol.restDay).plateFont(.title)
            Text(verbatim: day.name).plateFont(.plateTitle)
            Text(place == nil ? String(localized: "tap to train instead") : place?.formatted() ?? "")
                .plateFont(.note)
                .foregroundStyle(.inkSecondary)
        }
        .multilineTextAlignment(.center)
        .padding(PlateMetrics.padding)
        .frame(maxWidth: .infinity, minHeight: PlateMetrics.height, maxHeight: .infinity)
        .plateSurface(.missing)
        .accessibilityElement(children: .combine)
    }

    @ViewBuilder
    private func menu(_ day: WorkoutTemplateModel) -> some View {
        Button("Move", systemImage: Symbol.swap) { presenter.onMovePressed(day) }
        Button("Take Out", systemImage: Symbol.delete, role: .destructive) { presenter.onTakeOutPressed(day.id) }
            .disabled(!presenter.canTakeOut)
    }

    // MARK: - Rounds

    private var rounds: some View {
        VStack(alignment: .leading, spacing: Spacing.s) {
            HStack(spacing: Spacing.s) {
                Text("Rounds").plateFont(.plateTitle).accessibilityAddTraits(.isHeader)
                Spacer(minLength: 0)
                Button("One round fewer", systemImage: Symbol.decrease) { presenter.onRoundsPressed(-1) }
                    .disabled(!editor.canStepRounds(-1))
                Button("One round more", systemImage: Symbol.add) { presenter.onRoundsPressed(1) }
                    .disabled(!editor.canStepRounds(1))
            }
            .buttonStyle(.plateRoundOnCanvas)
            Button { presenter.onLengthPressed() } label: {
                VStack(alignment: .leading, spacing: Spacing.s) {
                    PlanRoundsStrip(editor: editor)
                    Text(verbatim: editor.roundsText).plateFont(.detail).foregroundStyle(.inkSecondary)
                }
                .contentShape(.rect)
            }
            .buttonStyle(.platePress)
            .accessibilityElement(children: .ignore)
            .accessibilityLabel("How long")
            .accessibilityValue("\(editor.rounds) rounds, \(editor.roundsText)")
            .accessibilityAddTraits(.isButton)
        }
        .padding(.top, Spacing.s)
    }

    // MARK: - The foot

    private struct FootPhase: Equatable {
        let main: PlanPresenter.Main
        let isNaming: Bool
        let isChanged: Bool
    }

    private var footPhase: FootPhase {
        FootPhase(main: presenter.main, isNaming: presenter.isNaming, isChanged: presenter.change != nil)
    }

    /// Folded, it has no room for the keyboard's note, the moving buttons or Undo.
    private var footStaysWhole: Bool { presenter.isNaming || presenter.movingPlace != nil || presenter.change != nil }

    @ViewBuilder
    private var foot: some View {
        if presenter.isNaming {
            NamingFoot(others: presenter.othersWithName) { presenter.isNaming = false }
        } else if let change = presenter.change, presenter.movingId == nil {
            ChangeFoot(change: change) { Task { await presenter.onUndoChangePressed() } } main: {
                Button(mainTitle, systemImage: mainSymbol) { Task { await presenter.onMainPressed() } }
                    .buttonStyle(.platePrimaryWide)
                    .disabled(!presenter.isMainEnabled)
                    .accessibilityIdentifier(mainIdentifier)
            }
        } else if let place = presenter.movingPlace {
            VStack(spacing: Spacing.m) {
                AdaptiveStack(spacing: Spacing.s) {
                    Button("Earlier", systemImage: Symbol.moveEarlier) { presenter.onStepPressed(-1) }.disabled(place == 0)
                    Button("Later", systemImage: Symbol.moveLater) { presenter.onStepPressed(1) }
                        .disabled(place == editor.plan.workoutTemplates.count - 1)
                }
                .buttonStyle(PlateQuietStyle(isWide: true))
                Button("Done", systemImage: Symbol.selected) { Task { await presenter.onMainPressed() } }.buttonStyle(.platePrimaryWide)
            }
        } else {
            let before = editor.savedSetsARound, isChanged = editor.lastSave == nil && !editor.isNew && before != editor.setsARound
            PlanFoot(
                figure: editor.setsARound.formatted(),
                unit: isChanged ? String(localized: "sets a round, was \(before)") : String(localized: "sets a round"),
                changes: presenter.main == .save ? editor.changes.count : 0,
                onChanges: { presenter.onChangesPressed() },
                title: mainTitle,
                symbol: mainSymbol,
                isEnabled: presenter.isMainEnabled,
                identifier: mainIdentifier,
                action: { Task { await presenter.onMainPressed() } }
            )
        }
    }

    private var mainIdentifier: String {
        switch presenter.main {
        case .start: return "ProgramDesign.activate"
        case .save: return "ProgramDesign.save"
        default: return "ProgramDesign.main"
        }
    }

    private var mainTitle: String {
        switch presenter.main {
        case .keepEditing: return String(localized: "Keep Editing")
        case .save: return String(localized: "Save \(editor.changes.count) Changes")
        case .start: return String(localized: "Start Program")
        case .addToProgram: return String(localized: "Add This Block")
        case .nextWorkout: return String(localized: "Next Workout")
        case .whatNext: return String(localized: "What's Next")
        case .done, .doneMoving: return String(localized: "Done")
        }
    }

    private var mainSymbol: String {
        switch presenter.main {
        case .keepEditing: return Symbol.edit
        case .start, .nextWorkout, .whatNext: return Symbol.start
        case .addToProgram: return Symbol.add
        case .save, .done, .doneMoving: return Symbol.selected
        }
    }

    // MARK: - The bar

    @ToolbarContentBuilder
    private var toolbar: some ToolbarContent {
        // A plan being made keeps the system's back button, to step back to where it started from.
        // The page of a program does too.
        if !presenter.isPage, !editor.isNew || isFirst {
            ToolbarItem(placement: .cancellationAction) {
                Button(role: .close) { presenter.onClosePressed() }.accessibilityIdentifier("ProgramDesign.close")
            }
        }
        ToolbarItem(placement: .topBarTrailing) {
            Menu {
                if presenter.canSaveWithoutStarting {
                    Button("Save Without Starting", systemImage: Symbol.selected) { Task { await presenter.onSaveWithoutStartingPressed() } }
                }
                if editor.isNew {
                    Button("Name and Color", systemImage: Symbol.edit) { presenter.onNamePressed() }
                } else {
                    Button("Rename", systemImage: Symbol.edit) { presenter.onRenamePressed() }
                    Button("Color", systemImage: Symbol.color) { presenter.onNamePressed() }
                }
                Button("Change the Order", systemImage: Symbol.swap) { presenter.onChangeOrderPressed() }
                    .disabled(!presenter.canTakeOut)
                if presenter.earlierVersion != nil {
                    Button("The Way It Was", systemImage: Symbol.history) { presenter.onEarlierVersionPressed() }
                }
                if presenter.canStartAgain {
                    Button("Start Again", systemImage: Symbol.undo) { presenter.onStartAgainPressed() }
                }
                if !editor.isNew {
                    Button("Share with Friends", systemImage: Symbol.share) { presenter.onSharePressed() }
                    Button(presenter.isPage ? "Delete Program" : "Delete Block", systemImage: Symbol.delete, role: .destructive) {
                        presenter.onDeletePressed()
                    }
                }
            } label: {
                Label("More", systemImage: Symbol.more)
            }
            .accessibilityIdentifier("ProgramDesign.more")
        }
    }
}

extension CoreBuilder {

    func mesocycleDesignView(router: AnyRouter, delegate: MesocycleDesignDelegate) -> some View {
        PlanView(
            presenter: PlanPresenter(
                interactor: interactor,
                router: CoreRouter(router: router, builder: self),
                plan: delegate.plan,
                isNew: true,
                onComplete: delegate.onComplete,
                onMade: delegate.onMade
            ),
            isFirst: delegate.isFirst
        )
    }

    func editMesocycleView(router: AnyRouter, delegate: EditMesocycleDelegate) -> some View {
        PlanView(presenter: PlanPresenter(
            interactor: interactor,
            router: CoreRouter(router: router, builder: self),
            plan: delegate.mesocycle,
            isNew: false,
            program: delegate
        ))
    }
}

extension CoreRouter {

    func showMesocycleDesignView(delegate: MesocycleDesignDelegate) {
        router.showScreen(.push) { router in
            builder.mesocycleDesignView(router: router, delegate: delegate)
        }
    }

    /// The same, on a page of its own over whatever is showing.
    func showNewMesocycleView(delegate: MesocycleDesignDelegate) {
        var delegate = delegate
        delegate.isFirst = true
        router.showScreen(.fullScreenCover) { [delegate] router in
            builder.mesocycleDesignView(router: router, delegate: delegate)
        }
    }

    func showEditMesocycleView(delegate: EditMesocycleDelegate) {
        router.showScreen(.sheet) { router in
            builder.editMesocycleView(router: router, delegate: delegate)
        }
    }
}

#Preview("Editing") {
    let builder = CoreBuilder(interactor: CoreInteractor(container: DevPreview.shared.container()))
    RouterView { router in
        builder.editMesocycleView(router: router, delegate: EditMesocycleDelegate(mesocycle: .mock))
    }
}

#Preview("New") {
    let builder = CoreBuilder(interactor: CoreInteractor(container: DevPreview.shared.container()))
    RouterView { router in
        builder.mesocycleDesignView(router: router, delegate: .empty(authorId: "user123"))
    }
}
