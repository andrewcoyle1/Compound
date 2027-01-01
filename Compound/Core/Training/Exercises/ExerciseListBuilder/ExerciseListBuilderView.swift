import SwiftUI

struct ExerciseListBuilderDelegate {
    var onExerciseSelectionChanged: ((ExerciseModel) -> Void)?
    /// Optional list of exercises that should display as "selected" in the UI.
    /// If `nil`, no selection state is shown.
    var selectedExercises: [ExerciseModel]?
}

/// The exercise library, to tap one of. What it is for is said by `title`.
struct ExerciseListBuilderView: View {

    @State var presenter: ExerciseListBuilderPresenter

    let delegate: ExerciseListBuilderDelegate
    var title = String(localized: "Exercises")
    var subtitle = ""

    @State private var area: BodyArea = .all
    @State private var showsFilters = false

    @Environment(\.dynamicTypeSize) private var dynamicTypeSize

    var body: some View {
        let exercises = presenter.filteredExercises.filter { area.trains($0) }
        PlanPage(title: title, subtitle: subtitle) {
            PickRow(options: BodyArea.allCases, selection: $area, title: \.name)
            if showsFilters || presenter.filters.isActive {
                ExerciseFilterBar(presenter: presenter).padding(.horizontal, -Spacing.l)
            }
            if exercises.isEmpty {
                NoExercisesFound(
                    onClear: presenter.filters.isActive ? { presenter.onResetFiltersPressed() } : nil,
                    onNew: { presenter.onAddExercisePressed() }
                )
            } else {
                LazyVGrid(columns: ExerciseTile.columns(dynamicTypeSize), spacing: PlateMetrics.gap) {
                    ForEach(exercises) { tile($0) }
                }
            }
        }
        .toolbar {
            ToolbarItem(placement: .topBarTrailing) {
                Button("Filters", systemImage: Symbol.filter) {
                    withReducedMotionAnimation(.plate) { showsFilters.toggle() }
                }
            }
            ToolbarItem(placement: .topBarTrailing) {
                Button("New Exercise", systemImage: Symbol.add) { presenter.onAddExercisePressed() }
            }
        }
        .footCard(foldsBesideTab: true) {
            SearchFoot(prompt: String(localized: "Search \(presenter.exerciseCount) exercises"), text: $presenter.searchText)
        }
    }

    private func tile(_ exercise: ExerciseModel) -> some View {
        let isPicked = delegate.selectedExercises?.contains(exercise) == true
        return ExerciseTile(
            name: exercise.name,
            imageName: Constants.exerciseImageName(for: exercise),
            focus: MuscleFocus(exercise),
            isPicked: isPicked
        ) {
            presenter.onExercisePressed(exercise: exercise, onExerciseSelectionChanged: delegate.onExerciseSelectionChanged)
        }
        .accessibilityAddTraits(isPicked ? .isSelected : [])
        .accessibilityIdentifier("ExerciseList.\(exercise.name)")
    }
}

extension CoreBuilder {

    func exerciseListBuilderView(router: AnyRouter, delegate: ExerciseListBuilderDelegate) -> some View {
        ExerciseListBuilderView(
            presenter: ExerciseListBuilderPresenter(
                interactor: interactor,
                router: CoreRouter(router: router, builder: self)
            ),
            delegate: delegate
        )
    }

}

extension CoreRouter {

    func showExerciseListBuilderView(delegate: ExerciseListBuilderDelegate) {
        router.showScreen(.push) { router in
            builder.exerciseListBuilderView(router: router, delegate: delegate)
        }
    }

}

#Preview {
    let container = DevPreview.shared.container()
    let builder = CoreBuilder(interactor: CoreInteractor(container: container))
    let delegate = ExerciseListBuilderDelegate()

    return RouterView { router in
        builder.exerciseListBuilderView(router: router, delegate: delegate)
    }
}
