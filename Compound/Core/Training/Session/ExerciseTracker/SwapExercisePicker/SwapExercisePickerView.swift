//
//  SwapExercisePickerView.swift
//  Compound
//

import SwiftUI

/// What comes closest to the exercise being swapped, or the whole library to search.
struct SwapExercisePickerView: View {

    @State var presenter: SwapExercisePickerPresenter

    @Environment(\.dynamicTypeSize) private var dynamicTypeSize

    var body: some View {
        content
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button(role: .close) { presenter.onDismissPressed() }
                }
                if presenter.isSearching, !presenter.choices.isEmpty {
                    ToolbarItem(placement: .topBarTrailing) {
                        Button("Closest", systemImage: Symbol.swap) { presenter.onClosestPressed() }
                    }
                }
            }
            .reducedMotionAnimation(.plate, value: presenter.isSearching)
            .onAppear { presenter.onViewAppear() }
    }

    @ViewBuilder
    private var content: some View {
        if presenter.isSearching {
            library
        } else {
            closest
        }
    }

    private var closest: some View {
        PlanPage(title: String(localized: "Swap \(presenter.replacing?.name ?? "")"), subtitle: String(localized: "just today")) {
            PlateGrid {
                ForEach(presenter.choices) { choice in
                    let isPicked = choice.id == presenter.pickedId
                    Button { presenter.onPicked(choice) } label: {
                        ArtPlate(
                            title: choice.exercise.name,
                            detail: choice.detail,
                            imageName: Constants.exerciseImageName(for: choice.exercise),
                            focus: MuscleFocus(choice.exercise),
                            surface: isPicked ? .picked : .surface,
                            isWarned: choice.isInWorkout
                        )
                    }
                    .buttonStyle(.platePress)
                    .accessibilityAddTraits(isPicked ? .isSelected : [])
                }
                AddPlate(title: String(localized: "Any Exercise"), symbol: Symbol.search) { presenter.onAnyPressed() }
            }
        }
        .footAction(
            presenter.picked.map { String(localized: "Swap to \($0.exercise.name)") } ?? String(localized: "Swap"),
            symbol: Symbol.swap,
            isEnabled: presenter.picked != nil
        ) { presenter.onSwapPressed() }
    }

    private var library: some View {
        let alternatives = presenter.plannedAlternatives
        let exercises = presenter.filteredExercises
        return PlanPage(title: String(localized: "Swap Exercise"), subtitle: String(localized: "just today")) {
            if !alternatives.isEmpty {
                Text("Planned alternatives").plateFont(.title).accessibilityAddTraits(.isHeader)
                tiles(alternatives)
                Text("All Exercises").plateFont(.title).accessibilityAddTraits(.isHeader).padding(.top, Spacing.s)
            }
            if exercises.isEmpty {
                Text("No results for “\(presenter.searchText)”").plateFont(.body).foregroundStyle(.inkSecondary)
            }
            tiles(exercises)
        }
        .footCard {
            SearchFoot(prompt: String(localized: "Search \(presenter.exerciseCount) exercises"), text: $presenter.searchText)
        }
    }

    private func tiles(_ exercises: [ExerciseModel]) -> some View {
        LazyVGrid(columns: ExerciseTile.columns(dynamicTypeSize), spacing: PlateMetrics.gap) {
            ForEach(exercises) { exercise in
                ExerciseTile(
                    name: exercise.name,
                    imageName: Constants.exerciseImageName(for: exercise),
                    focus: MuscleFocus(exercise)
                ) {
                    presenter.onExerciseSelected(exercise)
                }
            }
        }
    }
}

#Preview {
    let container = DevPreview.shared.container()
    let builder = CoreBuilder(interactor: CoreInteractor(container: container))
    RouterView { router in
        builder.swapExercisePickerView(
            router: router,
            delegate: SwapExerciseDelegate(replacingId: ExerciseModel.mocks.first?.id),
            onSelect: { _ in }
        )
    }
}

extension CoreBuilder {
    func swapExercisePickerView(
        router: AnyRouter,
        delegate: SwapExerciseDelegate,
        onSelect: @escaping (ExerciseModel) -> Void
    ) -> some View {
        SwapExercisePickerView(
            presenter: SwapExercisePickerPresenter(
                interactor: interactor,
                router: CoreRouter(router: router, builder: self),
                delegate: delegate,
                onSelect: onSelect
            )
        )
    }
}

extension CoreRouter {
    /// The choice is handed over once the sheet is down, so a question it raises (swapping away
    /// logged sets) is asked from the tracker rather than lost under a closing sheet.
    func showSwapExercisePickerView(delegate: SwapExerciseDelegate, onSelect: @escaping (ExerciseModel) -> Void) {
        var selected: ExerciseModel?
        router.showScreen(
            .sheet,
            onDidDismiss: {
                if let selected { onSelect(selected) }
            },
            destination: { router in
                builder.swapExercisePickerView(router: router, delegate: delegate, onSelect: { selected = $0 })
            }
        )
    }
}
