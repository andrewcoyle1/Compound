//
//  PlanWorkoutView.swift
//  Compound
//

import SwiftUI

/// One workout of a plan: its exercises in order, each saying what it asks and what it was.
struct PlanWorkoutView: View {
    @State var presenter: PlanWorkoutPresenter

    private var editor: PlanEditor { presenter.editor }

    var body: some View {
        PlanPage(title: presenter.day?.name ?? "", subtitle: presenter.subtitle) {
            PlanDayStrip(
                days: editor.plan.workoutTemplates,
                selectedId: presenter.dayId,
                detail: { presenter.stripDetail($0) },
                onPick: { presenter.onDayPicked($0) }
            )
            exercises
            if presenter.mode == .opening { sometimes }
        }
        .toolbar { toolbar }
        .footCard(phase: presenter.mode, foldsBesideTab: true, staysWhole: presenter.mode != .opening) { foot }
        .reducedMotionAnimation(.plate, value: presenter.exercises.map(\.id))
        .onAppear { presenter.onViewAppear() }
        .onDisappear { presenter.onViewDisappear() }
    }

    // MARK: - Too long, or not at every gym

    @ViewBuilder
    private var sometimes: some View {
        if let over = presenter.overText {
            ChoiceRow(title: over, detail: String(localized: "ways to get it back"), symbol: Symbol.duration, isPicked: false) { presenter.onOverPressed() }
        }
        ForEach(presenter.gymNotes) { note in
            ChoiceRow(title: note.title, detail: String(localized: "swap them only when you train there"), symbol: Symbol.gym, isPicked: false) {
                presenter.onGymPressed(note)
            }
        }
    }

    // MARK: - Its exercises

    private var exercises: some View {
        PlateGrid {
            ForEach(Array(presenter.exercises.enumerated()), id: \.element.id) { index, exercise in
                plate(exercise, place: index + 1)
                    .contextMenu { menu(exercise) }
                    .movesByDragging(exercise.id) { presenter.onDropped($0, on: exercise) }
            }
            if presenter.mode == .opening {
                ForEach(presenter.takenOut) { exercise in
                    PutBackPlate(name: exercise.exercise.name) { presenter.onPutBackPressed(exercise) }
                }
                if presenter.main != .add || presenter.exercises.isEmpty {
                    AddPlate(title: String(localized: "Add an Exercise")) { presenter.onAddPressed() }
                }
            }
        }
    }

    private func plate(_ exercise: WorkoutTemplateExercise, place: Int) -> some View {
        let isPicked = presenter.mode == .moving(exercise.id) || presenter.picked.contains(exercise.id)
        return Button { presenter.onExercisePressed(exercise) } label: {
            ArtPlate(
                title: exercise.exercise.name,
                figure: presenter.targets(exercise),
                detail: presenter.detail(exercise),
                imageName: Constants.exerciseImageName(for: exercise.exercise),
                focus: MuscleFocus(exercise.exercise),
                surface: isPicked ? .picked : .surface,
                place: presenter.movingPlace == nil ? nil : place
            )
        }
        .buttonStyle(.platePress)
        .accessibilityAddTraits(isPicked ? .isSelected : [])
        .accessibilityIdentifier("PlanWorkout.exercise.\(place)")
    }

    @ViewBuilder
    private func menu(_ exercise: WorkoutTemplateExercise) -> some View {
        Button("Move", systemImage: Symbol.moveLater) { presenter.onMovePressed(exercise) }
        Button("Swap", systemImage: Symbol.swap) { presenter.onSwapPressed(exercise) }
        if let name = presenter.standInName(exercise) {
            Button("Not \(name) in Round \(presenter.round)", systemImage: Symbol.close) { presenter.onDropStandInPressed(exercise) }
        }
        if exercise.supersetGroupId != nil {
            Button("Remove from superset", systemImage: Symbol.superset) { presenter.onUnpairPressed(exercise) }
        } else if presenter.canPair {
            Button("Make a Superset", systemImage: Symbol.superset) { presenter.onPairPressed(exercise) }
        }
        Button("Take Out", systemImage: Symbol.delete, role: .destructive) { presenter.onTakeOutPressed(exercise) }
    }

    // MARK: - The foot

    @ViewBuilder
    private var foot: some View {
        switch presenter.mode {
        case .opening:
            PlanFoot(
                figure: presenter.setsText,
                unit: presenter.unitText,
                method: .workoutLength,
                changes: presenter.main == .save ? editor.changes.count : 0,
                onChanges: { presenter.onChangesPressed() },
                title: presenter.main == .save ? String(localized: "Save \(editor.changes.count) Changes") : String(localized: "Add an Exercise"),
                symbol: presenter.main == .save ? Symbol.selected : Symbol.add,
                isEnabled: presenter.isMainEnabled,
                identifier: "PlanWorkout.main",
                action: { Task { await presenter.onMainPressed() } }
            )
        case .moving:
            let place = presenter.movingPlace ?? 0
            VStack(spacing: Spacing.m) {
                AdaptiveStack(spacing: Spacing.s) {
                    Button("Earlier", systemImage: Symbol.moveEarlier) { presenter.onStepPressed(-1) }.disabled(place == 0)
                    Button("Later", systemImage: Symbol.moveLater) { presenter.onStepPressed(1) }.disabled(place >= presenter.exercises.count - 1)
                }
                .buttonStyle(PlateQuietStyle(isWide: true))
                main(String(localized: "Done"), Symbol.selected)
            }
        case .pairing:
            VStack(spacing: Spacing.m) {
                Button("Cancel") { presenter.onPairCancelled() }.buttonStyle(PlateQuietStyle(isWide: true))
                main(String(localized: "Make It a Superset"), Symbol.superset)
            }
        }
    }

    private func main(_ title: String, _ symbol: String) -> some View {
        Button(title, systemImage: symbol) { Task { await presenter.onMainPressed() } }
            .buttonStyle(.platePrimaryWide)
            .disabled(!presenter.isMainEnabled)
    }

    private var toolbar: some ToolbarContent {
        ToolbarItem(placement: .topBarTrailing) {
            Menu {
                Button("Rename", systemImage: Symbol.edit) { presenter.onRenamePressed() }
                if let first = presenter.exercises.first {
                    Button("Change the Order", systemImage: Symbol.swap) { presenter.onMovePressed(first) }
                }
                if presenter.canPair {
                    Button("Make a Superset", systemImage: Symbol.superset) { presenter.onPairPressed() }
                }
                Button("Take Out of the Block", systemImage: Symbol.delete, role: .destructive) { presenter.onTakeOutDayPressed() }
                    .disabled(!presenter.canTakeOutDay)
            } label: {
                Label("More", systemImage: Symbol.more)
            }
        }
    }
}

extension CoreBuilder {
    func planWorkoutView(router: AnyRouter, delegate: PlanWorkoutDelegate) -> some View {
        PlanWorkoutView(presenter: PlanWorkoutPresenter(
            interactor: interactor,
            router: CoreRouter(router: router, builder: self),
            delegate: delegate
        ))
    }
}

extension CoreRouter {
    func showPlanWorkoutView(delegate: PlanWorkoutDelegate) {
        router.showScreen(.push) { router in
            builder.planWorkoutView(router: router, delegate: delegate)
        }
    }
}

#Preview {
    let builder = CoreBuilder(interactor: CoreInteractor(container: DevPreview.shared.container()))
    let editor = PlanEditor(interactor: builder.interactor, plan: .mock, isNew: false)
    RouterView { router in
        builder.planWorkoutView(router: router, delegate: PlanWorkoutDelegate(editor: editor, dayId: editor.plan.workoutTemplates[0].id))
    }
}
