//
//  CreateWorkoutView.swift
//  Compound
//
//  Created by Andrew Coyle on 24/09/2025.
//

import SwiftUI

struct CreateWorkoutDelegate {
    /// Set when editing: the page opens filled in, and saving updates this template.
    var workoutTemplate: WorkoutTemplateModel?
}

/// A workout on one page: its name, its gym and its exercises in order.
struct CreateWorkoutView: View {

    @State var presenter: CreateWorkoutPresenter

    @FocusState private var isNaming: Bool

    var body: some View {
        PlanPage(title: presenter.isNew ? String(localized: "New Workout") : String(localized: "Edit Workout"), subtitle: presenter.subtitle) {
            if presenter.mode == .opening {
                name
                gym
            }
            exercises
        }
        .scrollDismissesKeyboard(.interactively)
        .toolbar { toolbar }
        .footCard(phase: presenter.mode) { foot }
        .reducedMotionAnimation(.plate, value: presenter.exercises.map(\.id))
        .reducedMotionAnimation(.plate, value: presenter.mode)
        .onAppear { presenter.onViewAppear() }
        .onDisappear { presenter.onViewDisappear() }
    }

    // MARK: - Its name and gym

    private var name: some View {
        VStack(alignment: .leading, spacing: Spacing.xxs) {
            Text("Name").plateFont(.noteStrong).foregroundStyle(.inkSecondary).accessibilityHidden(true)
            TextField("Name", text: $presenter.name, prompt: Text(verbatim: presenter.suggestedName), axis: .vertical)
                .plateFont(.title)
                .textInputAutocapitalization(.words)
                .focused($isNaming)
                .accessibilityIdentifier("CreateWorkout.name")
        }
        .padding(Spacing.l)
        .frame(maxWidth: .infinity, alignment: .leading)
        .plateSurface(isRinged: isNaming)
        .onTapGesture { isNaming = true }
    }

    private var gym: some View {
        Menu {
            Picker("Gym", selection: Binding(get: { presenter.gymId ?? "" }, set: { presenter.onGymPicked($0) })) {
                ForEach(presenter.gyms) { Text(verbatim: $0.name).tag($0.id) }
            }
            Button("New Gym", systemImage: Symbol.add) { presenter.onNewGymPressed() }
        } label: {
            HStack(spacing: Spacing.s) {
                Image(systemName: Symbol.gym).accessibilityHidden(true)
                Text(verbatim: presenter.gymName).lineLimit(1)
                Image(systemName: Symbol.choose).plateFont(.note).foregroundStyle(.inkSecondary).accessibilityHidden(true)
            }
        }
        .buttonStyle(PickStyle(isPicked: false))
        .accessibilityLabel("Gym")
        .accessibilityValue(Text(verbatim: presenter.gymName))
    }

    // MARK: - Its exercises

    private var exercises: some View {
        PlateGrid {
            ForEach(Array(presenter.exercises.enumerated()), id: \.element.id) { index, exercise in
                plate(exercise, place: index + 1)
                    .contextMenu { menu(exercise) }
                    .movesByDragging(exercise.id) { presenter.onDropped($0, on: exercise) }
            }
            if presenter.mode == .opening, !presenter.exercises.isEmpty {
                NewPlate(title: String(localized: "Add Exercises")) { presenter.onAddPressed() }
                    .accessibilityIdentifier("CreateWorkout.add")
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
                place: place
            )
        }
        .buttonStyle(.platePress)
        .accessibilityAddTraits(isPicked ? .isSelected : [])
        .accessibilityIdentifier("CreateWorkout.exercise.\(exercise.exercise.name)")
    }

    @ViewBuilder
    private func menu(_ exercise: WorkoutTemplateExercise) -> some View {
        Button("Move", systemImage: Symbol.moveLater) { presenter.onMovePressed(exercise) }
        if exercise.supersetGroupId != nil {
            Button("Remove from superset", systemImage: Symbol.superset) { presenter.onUnpairPressed(exercise) }
        } else if presenter.canPair {
            Button("Make a Superset", systemImage: Symbol.superset) { presenter.onPairPressed(exercise) }
        }
        Button("Take Out", systemImage: Symbol.delete, role: .destructive) { presenter.onTakeOutPressed(exercise) }
    }

    @ToolbarContentBuilder
    private var toolbar: some ToolbarContent {
        ToolbarItem(placement: .cancellationAction) {
            Button(role: .close) { presenter.onClosePressed() }
        }
        if let first = presenter.exercises.first, presenter.canPair, presenter.mode == .opening {
            ToolbarItem(placement: .topBarTrailing) {
                Menu {
                    Button("Change the Order", systemImage: Symbol.swap) { presenter.onMovePressed(first) }
                    Button("Make a Superset", systemImage: Symbol.superset) { presenter.onPairPressed() }
                } label: {
                    Label("More", systemImage: Symbol.more)
                }
                .accessibilityIdentifier("CreateWorkout.more")
            }
        }
    }

    // MARK: - The foot

    @ViewBuilder
    private var foot: some View {
        switch presenter.mode {
        case .opening where presenter.exercises.isEmpty:
            wide(String(localized: "Add Exercises"), Symbol.add) { presenter.onAddPressed() }
        case .opening:
            VStack(spacing: Spacing.m) {
                FootFigure(figure: presenter.setsText, detail: presenter.unitText, method: .workoutLength) {
                    Button("Save") { presenter.onSavePressed() }
                        .buttonStyle(.platePrimary)
                        .disabled(!presenter.canSave)
                        .accessibilityIdentifier("CreateWorkout.save")
                }
                if !presenter.muscles.isEmpty { MuscleSplit(muscles: presenter.muscles) }
            }
        case .moving:
            let place = presenter.movingPlace ?? 0
            VStack(spacing: Spacing.m) {
                AdaptiveStack(spacing: Spacing.s) {
                    Button("Earlier", systemImage: Symbol.moveEarlier) { presenter.onStepPressed(-1) }.disabled(place == 0)
                    Button("Later", systemImage: Symbol.moveLater) { presenter.onStepPressed(1) }.disabled(place >= presenter.exercises.count - 1)
                }
                .buttonStyle(PlateQuietStyle(isWide: true))
                wide(String(localized: "Done"), Symbol.selected) { presenter.onModeDone() }
            }
        case .pairing:
            VStack(spacing: Spacing.m) {
                Button("Cancel") { presenter.onModeDone() }.buttonStyle(PlateQuietStyle(isWide: true))
                wide(String(localized: "Make It a Superset"), Symbol.superset) { presenter.onPairConfirmed() }
                    .disabled(presenter.picked.count < 2)
            }
        }
    }

    private func wide(_ title: String, _ symbol: String, action: @escaping () -> Void) -> some View {
        Button(title, systemImage: symbol, action: action)
            .buttonStyle(.platePrimaryWide)
            .accessibilityIdentifier("CreateWorkout.main")
    }
}

extension CoreBuilder {
    func createWorkoutView(router: AnyRouter, delegate: CreateWorkoutDelegate) -> some View {
        CreateWorkoutView(
            presenter: CreateWorkoutPresenter(
                interactor: interactor,
                router: CoreRouter(router: router, builder: self),
                template: delegate.workoutTemplate
            )
        )
    }
}

extension CoreRouter {
    func showCreateWorkoutView(delegate: CreateWorkoutDelegate) {
        router.showScreen(.fullScreenCover) { router in
            builder.createWorkoutView(router: router, delegate: delegate)
        }
    }
}

#Preview("New") {
    let builder = CoreBuilder(interactor: CoreInteractor(container: DevPreview.shared.container()))
    RouterView { router in
        builder.createWorkoutView(router: router, delegate: CreateWorkoutDelegate())
    }
}

#Preview("Editing") {
    let builder = CoreBuilder(interactor: CoreInteractor(container: DevPreview.shared.container()))
    RouterView { router in
        builder.createWorkoutView(router: router, delegate: CreateWorkoutDelegate(workoutTemplate: .mock))
    }
}
