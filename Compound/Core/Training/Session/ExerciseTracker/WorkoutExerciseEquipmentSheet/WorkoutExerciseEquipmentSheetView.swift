//
//  WorkoutExerciseEquipmentSheetView.swift
//  Compound
//
//  Sheet that displays equipment variations for an exercise and lets the user pick one.
//

import SwiftUI

struct WorkoutExerciseEquipmentSheetDelegate {
    let exercise: Binding<WorkoutExerciseModel>
    let onSelect: (String?) -> Void
    /// The gym was edited from a variation's equipment, and saved as this.
    var onGymEdited: @MainActor (GymProfileModel) -> Void = { _ in }
}

struct WorkoutExerciseEquipmentSheetView: View {

    @State var presenter: WorkoutExerciseEquipmentSheetPresenter
    let delegate: WorkoutExerciseEquipmentSheetDelegate

    var body: some View {
        PlanPage(title: delegate.exercise.wrappedValue.name, subtitle: String(localized: "Equipment")) {
            if presenter.isLoading {
                HStack(spacing: Spacing.s) {
                    MarkLoader()
                    Text("Loading variations...").plateFont(.detail).foregroundStyle(.inkSecondary)
                }
            } else if let error = presenter.loadError {
                ProgressNote(symbol: Symbol.equipment, title: String(localized: "No Equipment"), detail: error)
            } else {
                ForEach(presenter.variationItems) { variation($0) }
            }
        }
        .toolbar {
            // Picking a row applies it and closes; Close leaves the exercise as it was.
            ToolbarItem(placement: .cancellationAction) {
                Button(role: .close) {
                    presenter.onCancelPressed()
                }
            }
        }
        .task {
            await presenter.loadVariations(exercise: delegate.exercise.wrappedValue)
        }
        .onAppear {
            presenter.onViewAppear()
        }
        .onDisappear {
            presenter.onViewDisappear()
        }
    }

    private func variation(_ item: VariationDisplayItem) -> some View {
        HStack(spacing: Spacing.s) {
            ChoiceRow(
                title: item.name,
                detail: presenter.detail(for: item),
                symbol: Symbol.equipment,
                isPicked: presenter.chosenVariationId == item.id
            ) {
                presenter.onSelectVariation(id: item.id, onSelect: delegate.onSelect)
            }
            if presenter.canEditEquipment {
                Button("Edit \(item.name) equipment", systemImage: Symbol.edit) {
                    presenter.onEditVariationPressed(item, onGymEdited: delegate.onGymEdited)
                }
                .labelStyle(.iconOnly)
                .buttonStyle(.plateRoundOnCanvas)
            }
        }
    }
}

#Preview {
    @Previewable @State var exercise: WorkoutExerciseModel = .mock
    let container = DevPreview.shared.container()
    let builder = CoreBuilder(interactor: CoreInteractor(container: container))

    let delegate = WorkoutExerciseEquipmentSheetDelegate(exercise: $exercise) { _ in }
    RouterView { router in
        builder.workoutExerciseEquipmentSheetView(router: router, delegate: delegate)
    }
}

extension CoreBuilder {
    func workoutExerciseEquipmentSheetView(router: AnyRouter, delegate: WorkoutExerciseEquipmentSheetDelegate) -> some View {
        WorkoutExerciseEquipmentSheetView(
            presenter: WorkoutExerciseEquipmentSheetPresenter(
                interactor: interactor,
                router: CoreRouter(router: router, builder: self)
            ),
            delegate: delegate
        )
    }
}

extension CoreRouter {
    func showWorkoutExerciseEquipmentSheetView(delegate: WorkoutExerciseEquipmentSheetDelegate) {
        router.showScreen(.sheetConfig(config: .half)) { router in
            builder.workoutExerciseEquipmentSheetView(router: router, delegate: delegate)
        }
    }
}
