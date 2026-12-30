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
        let exercises = presenter.shown(list.filteredExercises)
        PlanPage(title: String(localized: "Exercises"), subtitle: String(localized: "Your estimated max on each")) {
            PickRow(options: BodyArea.allCases, selection: $presenter.area, title: \.name)
            if presenter.showsFilters || list.filters.isActive {
                ExerciseFilterBar(presenter: list).padding(.horizontal, -Spacing.l)
            }
            if exercises.isEmpty {
                nothingFound
            } else {
                LazyVGrid(columns: columns, spacing: PlateMetrics.gap) {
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
        .footCard {
            SearchFoot(prompt: String(localized: "Search \(list.exerciseCount) exercises"), text: $list.searchText)
        }
        .onAppear { presenter.onViewAppear() }
        .onDisappear { presenter.onViewDisappear() }
    }

    private var columns: [GridItem] {
        Array(repeating: GridItem(.flexible(), spacing: PlateMetrics.gap, alignment: .top), count: dynamicTypeSize.isAccessibilitySize ? 1 : 3)
    }

    private func tile(_ exercise: ExerciseModel) -> some View {
        ExerciseTile(
            name: exercise.name,
            imageName: Constants.exerciseImageName(for: exercise),
            figure: presenter.estimatedMax(of: exercise)
        ) {
            list.onExercisePressed(exercise: exercise, onExerciseSelectionChanged: presenter.onExercisePressed)
        }
        .accessibilityIdentifier("ExerciseList.\(exercise.name)")
    }

    private var nothingFound: some View {
        VStack(alignment: .leading, spacing: Spacing.m) {
            Text("No Matching Exercises").plateFont(.title).accessibilityAddTraits(.isHeader)
            Text("Try another word, or make it yourself.").plateFont(.detail).foregroundStyle(.inkSecondary)
            AdaptiveStack(spacing: Spacing.s) {
                if list.filters.isActive {
                    Button("Clear Filters") { list.onResetFiltersPressed() }.buttonStyle(.plateQuiet)
                }
                Button("New Exercise") { presenter.onNewPressed() }.buttonStyle(.plateQuiet)
            }
        }
        .padding(Spacing.l)
        .frame(maxWidth: .infinity, alignment: .leading)
        .plateSurface()
    }
}

/// An exercise in the library, three across.
private struct ExerciseTile: View {
    let name: String
    let imageName: String?
    let figure: String?
    let action: () -> Void

    private static let art: CGFloat = 72

    var body: some View {
        Button(action: action) {
            VStack(alignment: .leading, spacing: Spacing.xs) {
                ExerciseArt(imageName: imageName).frame(maxWidth: .infinity).frame(height: Self.art)
                Text(verbatim: name)
                    .plateFont(.noteStrong)
                    .lineLimit(2, reservesSpace: true)
                    .minimumScaleFactor(0.8)
                    .multilineTextAlignment(.leading)
                // Kept for one with no figure too, so that a row stays level.
                Text(verbatim: figure ?? " ").plateFont(.figureMini).accessibilityHidden(figure == nil)
            }
            .padding(Spacing.m)
            .frame(maxWidth: .infinity, alignment: .topLeading)
            .plateSurface()
        }
        .buttonStyle(.platePress)
        .accessibilityElement(children: .combine)
        .accessibilityAddTraits(.isButton)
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
