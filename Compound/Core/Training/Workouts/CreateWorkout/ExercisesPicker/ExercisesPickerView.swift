//
//  ExercisesPickerView.swift
//  Compound
//
//  Created by Andrew Coyle on 23/09/2025.
//

import SwiftUI

struct ExercisesPickerDelegate {
    var addedExercises: Binding<[WorkoutTemplateExercise]>
    /// Exercises that cannot be picked: choosing an exercise's substitutions leaves out the
    /// exercise itself.
    var excludedExerciseIds: Set<String> = []
}

/// Every exercise, to tap the ones to add. `list` searches and filters.
struct ExercisesPickerView: View {

    @State var presenter: ExercisesPickerPresenter
    @State var list: ExerciseListBuilderPresenter

    @Environment(\.dynamicTypeSize) private var dynamicTypeSize

    var body: some View {
        let exercises = presenter.shown(list.filteredExercises)
        PlanPage(title: String(localized: "Add Exercises"), subtitle: "") {
            PickRow(options: BodyArea.allCases, selection: $presenter.area, title: \.name)
            if presenter.showsFilters || list.filters.isActive {
                ExerciseFilterBar(presenter: list).padding(.horizontal, -Spacing.l)
            }
            if exercises.isEmpty {
                NoExercisesFound(
                    onClear: list.filters.isActive ? { list.onResetFiltersPressed() } : nil,
                    onNew: { list.onAddExercisePressed() }
                )
            } else {
                LazyVGrid(columns: ExerciseTile.columns(dynamicTypeSize), spacing: PlateMetrics.gap) {
                    ForEach(exercises) { tile($0) }
                }
            }
        }
        .toolbar { toolbar }
        .footCard(phase: presenter.workingExercises.isEmpty) { foot }
        .interactiveDismissDisabled(presenter.hasUnsavedChanges)
        .onAppear { presenter.onViewAppear() }
        .onDisappear { presenter.onViewDisappear() }
    }

    private func tile(_ exercise: ExerciseModel) -> some View {
        let isPicked = presenter.isPicked(exercise)
        return ExerciseTile(
            name: exercise.name,
            imageName: Constants.exerciseImageName(for: exercise),
            focus: MuscleFocus(exercise),
            isPicked: isPicked
        ) {
            list.onExercisePressed(exercise: exercise, onExerciseSelectionChanged: presenter.onExercisePressed)
        }
        .disabled(presenter.isLocked(exercise))
        .accessibilityAddTraits(isPicked ? .isSelected : [])
        .accessibilityIdentifier("ExerciseList.\(exercise.name)")
    }

    private var toolbar: some ToolbarContent {
        Group {
            ToolbarItem(placement: .cancellationAction) {
                Button(role: .close) { presenter.onDismissPressed() }
                    .accessibilityIdentifier("ExercisesPicker.close")
            }
            ToolbarItem(placement: .topBarTrailing) {
                Button("Filters", systemImage: Symbol.filter) {
                    withReducedMotionAnimation(.plate) { presenter.showsFilters.toggle() }
                }
            }
            ToolbarItem(placement: .topBarTrailing) {
                Button("New Exercise", systemImage: Symbol.add) { list.onAddExercisePressed() }
            }
        }
    }

    private var foot: some View {
        VStack(spacing: Spacing.m) {
            SearchFoot(prompt: String(localized: "Search \(list.exerciseCount) exercises"), text: $list.searchText)
            if !presenter.workingExercises.isEmpty {
                FootFigure(figure: presenter.workingExercises.count.formatted(), detail: String(localized: "picked")) {
                    Button("Add", systemImage: Symbol.add) { presenter.onSavePressed() }
                        .buttonStyle(.platePrimary)
                        .accessibilityIdentifier("ExercisesPicker.confirm")
                }
            }
        }
    }
}

extension CoreBuilder {
    func exercisesPickerView(router: AnyRouter, delegate: ExercisesPickerDelegate) -> some View {
        let coreRouter = CoreRouter(router: router, builder: self)
        return ExercisesPickerView(
            presenter: ExercisesPickerPresenter(interactor: interactor, router: coreRouter, delegate: delegate),
            list: ExerciseListBuilderPresenter(interactor: interactor, router: coreRouter)
        )
    }
}

extension CoreRouter {
    func showExercisesPickerView(delegate: ExercisesPickerDelegate) {
        router.showScreen(.sheet) { router in
            builder.exercisesPickerView(router: router, delegate: delegate)
        }
    }
}

#Preview {
    @Previewable @State var pickedExercises: [WorkoutTemplateExercise] = []
    let container = DevPreview.shared.container()
    let interactor = CoreInteractor(container: container)
    let builder = CoreBuilder(interactor: interactor)
    let delegate = ExercisesPickerDelegate(addedExercises: $pickedExercises)
    
    RouterView { router in
        builder.exercisesPickerView(router: router, delegate: delegate)
    }
    
}
