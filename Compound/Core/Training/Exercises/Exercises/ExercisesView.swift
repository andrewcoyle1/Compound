//
//  ExercisesView.swift
//  Compound
//
//  Created by Andrew Coyle on 23/09/2025.
//

import SwiftUI

/// Every exercise, with the user's estimated max on each. `list` searches and filters; the pickers use it too.
struct ExercisesView: View {

    @State var presenter: ExercisesPresenter
    @State var list: ExerciseListBuilderPresenter

    @Environment(\.dynamicTypeSize) private var dynamicTypeSize

    var body: some View {
        let exercises = presenter.shown(list.filteredExercises, isSearching: list.isSearching)
        PlanPage(title: String(localized: "Exercises"), subtitle: String(localized: "Your estimated max on each")) {
            PickRow(options: BodyArea.allCases, selection: $presenter.area, title: \.name)
            if presenter.showsFilters || list.filters.isActive {
                ExerciseFilterBar(presenter: list).padding(.horizontal, -Spacing.l)
            }
            if presenter.gapCount > 0, !list.isSearching {
                Button { presenter.onGapsPressed() } label: {
                    ProgressNote(
                        symbol: Symbol.edit,
                        title: String(localized: "\(presenter.gapCount) exercises have blanks"),
                        detail: String(localized: "They don’t say what they use or what they train.")
                    )
                }
                .buttonStyle(.platePress)
                .accessibilityIdentifier("ExerciseList.gaps")
            }
            if exercises.isEmpty {
                NoExercisesFound(
                    onClear: list.filters.isActive ? { list.onResetFiltersPressed() } : nil,
                    onNew: { presenter.onNewPressed() }
                )
            } else {
                LazyVGrid(columns: ExerciseTile.columns(dynamicTypeSize), spacing: PlateMetrics.gap) {
                    ForEach(exercises) { tile($0) }
                }
            }
        }
        .toolbar {
            ToolbarItem(placement: .topBarTrailing) {
                MethodInfoButton(.estimatedOneRepMax)
            }
            ToolbarItem(placement: .topBarTrailing) {
                Button("Filters", systemImage: Symbol.filter) {
                    withReducedMotionAnimation(.plate) { presenter.showsFilters.toggle() }
                }
            }
            ToolbarItem(placement: .topBarTrailing) {
                Button("New Exercise", systemImage: Symbol.add) { presenter.onNewPressed() }
            }
        }
        .footCard(foldsBesideTab: true) {
            SearchFoot(prompt: String(localized: "Search \(list.exerciseCount) exercises"), text: $list.searchText)
        }
        .onAppear { presenter.onViewAppear() }
        .onDisappear { presenter.onViewDisappear() }
    }

    private func tile(_ exercise: ExerciseModel) -> some View {
        ExerciseTile(
            name: exercise.name,
            imageName: Constants.exerciseImageName(for: exercise),
            focus: MuscleFocus(exercise),
            figure: presenter.estimatedMax(of: exercise)
        ) {
            list.onExercisePressed(exercise: exercise, onExerciseSelectionChanged: presenter.onExercisePressed)
        }
        .accessibilityIdentifier("ExerciseList.\(exercise.name)")
    }
}

extension CoreBuilder {
    func exercisesView(router: AnyRouter) -> some View {
        let coreRouter = CoreRouter(router: router, builder: self)
        return ExercisesView(
            presenter: ExercisesPresenter(interactor: interactor, router: coreRouter),
            list: ExerciseListBuilderPresenter(interactor: interactor, router: coreRouter)
        )
    }
}

extension CoreRouter {
    func showExercisesView() {
        router.showScreen(.push) { router in
            builder.exercisesView(router: router)
        }
    }
}

#Preview {
    let container = DevPreview.shared.container()
    let interactor = CoreInteractor(container: container)
    let builder = CoreBuilder(interactor: interactor)
    RouterView { router in
        builder.exercisesView(router: router)
    }

}
