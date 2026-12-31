import SwiftUI

struct ExerciseListBuilderDelegate {
    var onExerciseSelectionChanged: ((ExerciseModel) -> Void)?
    /// Optional list of exercises that should display as "selected" in the UI.
    /// If `nil`, no selection state is shown.
    var selectedExercises: [ExerciseModel]?
}

struct ExerciseListBuilderView: View {
    
    @State var presenter: ExerciseListBuilderPresenter
    
    let delegate: ExerciseListBuilderDelegate
    
    /// A checkmark only where the host tracks a selection; the plain library shows none.
    private func accessory(for exercise: ExerciseModel) -> ListRow.Accessory {
        guard let selected = delegate.selectedExercises else { return .none }
        return .checkmark(selected.contains(exercise))
    }
    
    var body: some View {
        List {
            if presenter.searchText.isEmpty {
                userExercisesSection
                systemExercisesSection
                // A filter can empty both sections, and a list with two bare headers and nothing
                // under them does not explain itself.
                if presenter.filters.isActive,
                   presenter.userExercises.isEmpty,
                   presenter.systemExercises.isEmpty {
                    noMatchesSection
                }
            } else {
                filteredExercisesSection
            }
        }
        .overlay {
            if !presenter.searchText.isEmpty && presenter.filteredExercises.isEmpty {
                ContentUnavailableView.search(text: presenter.searchText)
            }
        }
        .searchable(text: $presenter.searchText, placement: .navigationBarDrawer(displayMode: .always), prompt: Text("Search exercises"))
        .scrollIndicators(.hidden)
        .toolbarVisibility(.hidden)
        .safeAreaBar(edge: .top) {
            ExerciseFilterBar(presenter: presenter)
        }
    }
    
    private var userExercisesSection: some View {
        Section {
            if !presenter.userExercises.isEmpty {
                ForEach(presenter.userExercises) { exercise in
                    exerciseRow(exercise)
                }
            } else {
                ContentUnavailableView {
                    Label("No Custom Exercises", systemImage: Symbol.exercise)
                } description: {
                    Text("You have no custom exercises.")
                } actions: {
                    Button {
                        presenter.onAddExercisePressed()
                    } label: {
                        Text("Create Exercise")
                            .foregroundStyle(.onAction)
                    }
                    .buttonStyle(.borderedProminent)
                    .tint(.action)
                }
            }
        } header: {
            HStack {
                Text("Custom Exercises")
                Spacer()
                // The add belongs to this section, not the whole screen, so it sits in the header.
                Button {
                    presenter.onAddExercisePressed()
                } label: {
                    Image(systemName: Symbol.add)
                }
                .buttonStyle(.bordered)
                .buttonBorderShape(.circle)
                .accessibilityLabel("Add exercise")
            }
        }
    }

    private var systemExercisesSection: some View {
        Section {
            ForEach(presenter.systemExercises) { exercise in
                exerciseRow(exercise)
            }
        } header: {
            Text("Official Exercises")
        }
    }

    private var noMatchesSection: some View {
        Section {
            ContentUnavailableView(
                "No Matching Exercises",
                systemImage: Symbol.filter,
                description: Text("No exercise matches every filter. Try clearing one.")
            )
        }
    }

    private var filteredExercisesSection: some View {
        Section {
            ForEach(presenter.filteredExercises) { exercise in
                exerciseRow(exercise)
            }
        }
    }

    private func exerciseRow(_ exercise: ExerciseModel) -> some View {
        Button {
            presenter.onExercisePressed(
                exercise: exercise,
                onExerciseSelectionChanged: delegate.onExerciseSelectionChanged
            )
        } label: {
            ListRow(
                title: exercise.name,
                subtitle: exercise.description,
                imageName: Constants.exerciseImageName(for: exercise),
                resizingMode: .fit,
                initialsWhenMissing: true,
                accessory: accessory(for: exercise)
            )
            .contentShape(.rect)
        }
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
