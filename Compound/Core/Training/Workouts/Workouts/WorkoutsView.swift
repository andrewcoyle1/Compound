//
//  WorkoutsView.swift
//  Compound
//
//  Created by Andrew Coyle on 23/09/2025.
//

import SwiftUI

struct WorkoutsDelegate {
    var onWorkoutSelectionChanged: ((WorkoutTemplateModel) -> Void)?
}

/// Every workout: the plan's, the user's own and the ready-made ones. `list` searches them.
struct WorkoutsView: View {

    @State var presenter: WorkoutsPresenter
    @State var list: WorkoutListPresenterBuilder
    let delegate: WorkoutsDelegate

    @Environment(\.dynamicTypeSize) private var dynamicTypeSize

    var body: some View {
        let groups = presenter.groups(from: list)
        PlanPage(title: String(localized: "Workouts"), subtitle: String(localized: "\(list.workoutsCount) workouts")) {
            PickRow(options: WorkoutsPresenter.Scope.allCases, selection: $presenter.scope, title: \.name)
            if groups.isEmpty { nothing }
            ForEach(groups) { group in
                LibraryHeading(title: group.title, count: group.workouts.count)
                LazyVGrid(columns: columns, spacing: PlateMetrics.gap) {
                    ForEach(group.workouts) { workout in
                        LibraryPlate(
                            title: workout.name,
                            pictures: ExercisePicture.few(of: workout.exercises.map(\.exercise)),
                            figure: Format.sets(Double(workout.plannedSets)),
                            detail: presenter.detail(of: workout, in: group)
                        ) {
                            list.onWorkoutPressed(workout: workout, mesocycle: group.mesocycle, onWorkoutPressed: presenter.onWorkoutPressed)
                        }
                    }
                }
            }
            if list.searchText.isEmpty, presenter.scope == .all {
                NewPlate(title: String(localized: "New Workout")) { list.onAddWorkoutPressed() }
            }
        }
        .toolbar {
            ToolbarItem(placement: .topBarTrailing) {
                Button("New Workout", systemImage: Symbol.add) { list.onAddWorkoutPressed() }
            }
        }
        .footCard(foldsBesideTab: true) { SearchFoot(prompt: String(localized: "Search your workouts"), text: $list.searchText) }
        .onAppear { presenter.onViewAppear() }
        .onDisappear { presenter.onViewDisappear() }
    }

    private var columns: [GridItem] {
        Array(repeating: GridItem(.flexible(), spacing: PlateMetrics.gap, alignment: .top), count: dynamicTypeSize.isAccessibilitySize ? 1 : 2)
    }

    private var nothing: some View {
        Group {
            if list.searchText.isEmpty {
                Text("You aren't following a plan.")
            } else {
                Text("No results for “\(list.searchText)”")
            }
        }
        .plateFont(.detail)
        .foregroundStyle(.inkSecondary)
        .padding(.vertical, Spacing.l)
    }
}

extension CoreBuilder {
    func workoutsView(router: AnyRouter, delegate: WorkoutsDelegate) -> some View {
        let coreRouter = CoreRouter(router: router, builder: self)
        return WorkoutsView(
            presenter: WorkoutsPresenter(interactor: interactor, router: coreRouter),
            list: WorkoutListPresenterBuilder(interactor: interactor, router: coreRouter),
            delegate: delegate
        )
    }
}

extension CoreRouter {
    func showWorkoutsView(delegate: WorkoutsDelegate) {
        router.showScreen(.push) { router in
            builder.workoutsView(router: router, delegate: delegate)
        }
    }
}

#Preview {
    let container = DevPreview.shared.container()
    let interactor = CoreInteractor(container: container)
    let builder = CoreBuilder(interactor: interactor)
    let delegate = WorkoutsDelegate()
    RouterView { router in
        builder.workoutsView(router: router, delegate: delegate)
    }
    
}
