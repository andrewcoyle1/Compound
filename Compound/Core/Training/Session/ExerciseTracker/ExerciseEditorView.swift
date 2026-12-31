//
//  ExerciseEditorView.swift
//  Compound
//
//  A finished workout's exercise (`WorkoutSessionDetailView`): a row that opens onto its sets,
//  which stay editable, with everything else in its menu.
//

import SwiftUI

struct ExerciseEditorView<SetTrackerRow: View>: View {

    @AppStorage(ExerciseTrackerPresenter.showAutoRangesKey) private var showAutoRanges = false

    @State var presenter: ExerciseTrackerPresenter
    let delegate: ExerciseTrackerDelegate
    let isExpanded: Binding<Bool>

    @ViewBuilder var setTrackerRow: (SetTrackerRowDelegate) -> SetTrackerRow

    var body: some View {
        VStack(alignment: .leading, spacing: Spacing.s) {
            HStack(spacing: 0) {
                Button { isExpanded.wrappedValue.toggle() } label: {
                    EditorExerciseHeader(
                        exercise: exercise,
                        imageName: presenter.imageName(for: exercise),
                        exerciseNote: presenter.note(for: exercise)
                    )
                }
                .buttonStyle(.platePress)
                .accessibilityValue(isExpanded.wrappedValue ? Text("Expanded") : Text("Collapsed"))
                actions
            }
            if isExpanded.wrappedValue { sets }
        }
        .padding(PlateMetrics.padding)
        .frame(maxWidth: .infinity, alignment: .leading)
        .plateSurface()
        .reducedMotionAnimation(.plate, value: isExpanded.wrappedValue)
    }

    private var exercise: WorkoutExerciseModel { delegate.exercise.wrappedValue }

    private var sets: some View {
        VStack(alignment: .leading, spacing: 0) {
            ExerciseColumnHeadings(presenter: presenter, exercise: delegate.exercise)
            LoggedWarmupsGroup(sets: exercise.loggedWarmups) { row(for: $0) }
            ForEach(exercise.unfoldedSets) { row(for: $0) }
            Divider()
            AddSetButton {
                presenter.addSet(exercise: delegate.exercise)
            }
        }
    }

    private var actions: some View {
        Menu {
            Section {
                Button(exercise.notes == nil ? "Add note" : "Edit note", systemImage: Symbol.note) { presenter.openNotes(for: delegate) }
                ExerciseActionButtons(presenter: presenter, delegate: delegate)
            }
            if let onMove = delegate.onMove {
                Section {
                    let place = delegate.allWorkoutExercises.firstIndex { $0.id == exercise.id } ?? 0
                    Button("Earlier", systemImage: Symbol.moveEarlier) { onMove(-1) }.disabled(place == 0)
                    Button("Later", systemImage: Symbol.moveLater) { onMove(1) }.disabled(place >= delegate.allWorkoutExercises.count - 1)
                }
            }
            Section {
                Button("Exercise Settings", systemImage: Symbol.settings) { presenter.onExerciseSettingsPressed(exercise: exercise) }
                Button("Delete", systemImage: Symbol.delete, role: .destructive) {
                    presenter.deleteExercise(delegate.exercise, onDelete: delegate.onDeleteExercise)
                }
            }
        } label: {
            Image(systemName: Symbol.more)
                .plateFont(.plateTitle)
                .frame(width: PlateMetrics.target, height: PlateMetrics.target)
                .contentShape(.rect)
        }
        .buttonStyle(.plain)
        .accessibilityLabel("More for \(exercise.name)")
    }

    private func row(for set: WorkoutSetModel) -> some View {
        VStack(spacing: 0) {
            Divider()
            setTrackerRow(delegate.rowDelegate(for: set, showAutoRanges: showAutoRanges))
        }
    }
}

// MARK: - Previews

#Preview("Finished workout editor") {
    @Previewable @State var exercise = WorkoutExerciseModel.mock
    @Previewable @State var isExpanded = true
    let builder = CoreBuilder(interactor: CoreInteractor(container: DevPreview.shared.container()))

    RouterView { router in
        PlanPage(title: "Push", subtitle: "") {
            builder.exerciseEditorView(
                router: router,
                delegate: ExerciseTrackerDelegate(exercise: $exercise, lastExercise: nil),
                isExpanded: $isExpanded
            )
        }
    }
}

extension CoreBuilder {
    func exerciseEditorView(
        router: AnyRouter,
        delegate: ExerciseTrackerDelegate,
        isExpanded: Binding<Bool>
    ) -> some View {
        ExerciseEditorView(
            presenter: ExerciseTrackerPresenter(
                interactor: interactor,
                router: CoreRouter(router: router, builder: self)
            ),
            delegate: delegate,
            isExpanded: isExpanded,
            setTrackerRow: { delegate in
                self.setTrackerRowView(router: router, delegate: delegate)
            }
        )
    }
}
