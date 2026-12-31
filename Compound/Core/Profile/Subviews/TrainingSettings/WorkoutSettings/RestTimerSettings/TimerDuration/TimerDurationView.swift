import SwiftUI

struct TimerDurationDelegate {
    var eventParameters: [String: Any]? {
        nil
    }
}

struct TimerDurationView: View {

    @State var presenter: TimerDurationPresenter
    let delegate: TimerDurationDelegate

    var body: some View {
        PlanPage(title: String(localized: "Timer Duration"), subtitle: "") {
            SettingSection(
                title: "Default Timers", note: "Until you set a time for a type, compound sets of 6 reps or fewer rest 3:00.", method: .restIntervals
            ) {
                PlateGrid {
                    ForEach(ExerciseType.allCases, id: \.self) { type in
                        ChoicePlate(title: type.name, detail: presenter.formattedDuration(for: type), isPicked: false) {
                            presenter.onEditPressed(type: type)
                        }
                    }
                }
                // An action that asks first, set apart from the plates it resets.
                Button("Reset Default Timers") { presenter.onResetDefaultsPressed() }
                    .buttonStyle(.plateQuiet)
            }
            SettingSection(title: "Exercise Timers", note: "These take precedence over default timers") {
                ForEach(presenter.exerciseOverrides) { override in
                    HStack(spacing: Spacing.s) {
                        ChoiceRow(
                            title: override.name, detail: presenter.formattedDuration(seconds: override.seconds),
                            symbol: Symbol.duration, isPicked: false
                        ) {
                            presenter.onEditExerciseOverridePressed(override)
                        }
                        Button { presenter.removeExerciseOverride(override) } label: {
                            Image(systemName: Symbol.delete)
                        }
                        .buttonStyle(.plateRoundOnCanvas)
                        .accessibilityLabel(Text("Remove \(override.name)"))
                    }
                }
                ChoiceRow(
                    title: String(localized: "Add Exercise Timer"), detail: String(localized: "Set timers for specific exercises"),
                    symbol: Symbol.add, isPicked: false
                ) {
                    presenter.onAddExerciseTimerPressed()
                }
            }
        }
        .sheet(isPresented: $presenter.isEditingType) {
            if let type = presenter.editingType {
                durationPicker(title: type.name, onSave: { presenter.saveEdit() })
            }
        }
        .sheet(isPresented: $presenter.isEditingExercise) {
            durationPicker(
                title: presenter.editingExerciseName,
                onSave: { presenter.saveExerciseEdit() }
            )
        }
        .sheet(isPresented: $presenter.isAddingExerciseTimer) {
            TimerExercisePicker(exercises: presenter.exercisesWithoutOverride) { presenter.onExercisePicked($0) }
        }
        .onAppear {
            presenter.onViewAppear(delegate: delegate)
        }
        .onDisappear {
            presenter.onViewDisappear(delegate: delegate)
        }
    }

    // MARK: - Sheets

    private func durationPicker(title: String, onSave: @escaping () -> Void) -> some View {
        WheelsSheet(title: title, onDone: onSave) {
            Picker("Minutes", selection: $presenter.editMinutes) {
                ForEach(0..<10, id: \.self) { min in
                    Text("\(min) min").tag(min)
                }
            }
            Picker("Seconds", selection: $presenter.editSeconds) {
                ForEach([0, 15, 30, 45], id: \.self) { sec in
                    Text("\(sec) sec").tag(sec)
                }
            }
        }
    }
}

/// The library, to pick the exercise a timer of its own is for.
private struct TimerExercisePicker: View {
    let exercises: [ExerciseModel]
    let onPicked: (ExerciseModel) -> Void

    @State private var searchText = ""

    @Environment(\.dynamicTypeSize) private var dynamicTypeSize
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        let found = exercises.filter { searchText.isEmpty || $0.name.localizedCaseInsensitiveContains(searchText) }
        NavigationStack {
            PlanPage(title: String(localized: "Choose Exercise"), subtitle: "") {
                if found.isEmpty {
                    Text("No results for “\(searchText)”").plateFont(.body).foregroundStyle(.inkSecondary)
                }
                LazyVGrid(columns: ExerciseTile.columns(dynamicTypeSize), spacing: PlateMetrics.gap) {
                    ForEach(found) { exercise in
                        ExerciseTile(
                            name: exercise.name,
                            imageName: Constants.exerciseImageName(for: exercise),
                            focus: MuscleFocus(exercise)
                        ) {
                            onPicked(exercise)
                        }
                    }
                }
            }
            .footCard {
                SearchFoot(prompt: String(localized: "Search \(exercises.count) exercises"), text: $searchText)
            }
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button(role: .close) { dismiss() }
                }
            }
        }
    }
}

#Preview {
    let container = DevPreview.shared.container()
    let interactor = CoreInteractor(container: container)
    let builder = CoreBuilder(interactor: interactor)
    let delegate = TimerDurationDelegate()

    return RouterView { router in
        builder.timerDurationView(router: router, delegate: delegate)
    }
}

extension CoreBuilder {

    func timerDurationView(router: AnyRouter, delegate: TimerDurationDelegate) -> some View {
        TimerDurationView(
            presenter: TimerDurationPresenter(
                interactor: interactor,
                router: CoreRouter(router: router, builder: self)
            ),
            delegate: delegate
        )
    }

}

extension CoreRouter {

    func showTimerDurationView(delegate: TimerDurationDelegate) {
        router.showScreen(.push) { router in
            builder.timerDurationView(router: router, delegate: delegate)
        }
    }

}
