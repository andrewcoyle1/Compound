import SwiftUI

struct ExerciseSettingsDelegate {
    var exercise: ExerciseModel
    var eventParameters: [String: Any]? {
        nil
    }
}

struct ExerciseSettingsView: View {

    @State var presenter: ExerciseSettingsPresenter
    let delegate: ExerciseSettingsDelegate

    var body: some View {
        PlanPage(title: String(localized: "Exercise Settings"), subtitle: delegate.exercise.name) {
            PlateRows {
                TapRow(
                    title: String(localized: "Info"),
                    detail: delegate.exercise.description ?? String(localized: "View instructions, exercise details, and history"),
                    symbol: Symbol.info
                ) { presenter.onInfoPressed() }
                TapRow(title: String(localized: "Rest Timer"), detail: presenter.restSubtitle, symbol: Symbol.rest) {
                    presenter.onRestTimerPressed()
                }
                // For exercises worked one limb at a time, read off the metrics the exercise is tracked by.
                if presenter.isPerSide {
                    TapRow(
                        title: String(localized: "Rest Between Left/Right Sets"),
                        detail: presenter.sideSetRestSubtitle,
                        symbol: Symbol.splitSides
                    ) { presenter.onSideSetRestPressed() }
                }
                TapRow(title: String(localized: "Exercise Note"), detail: presenter.noteSubtitle, symbol: Symbol.note) {
                    presenter.onNotePressed()
                }
            }
            PlateRows {
                MenuRow(
                    name: String(localized: "Weight Unit"),
                    options: Array(ExerciseWeightUnit.allCases),
                    selection: Binding(get: { presenter.unitPreference.weightUnit }, set: { presenter.onSelectWeightUnit($0) }),
                    title: \.displayName
                )
                MenuRow(
                    name: String(localized: "Distance Unit"),
                    options: Array(ExerciseDistanceUnit.allCases),
                    selection: Binding(get: { presenter.unitPreference.distanceUnit }, set: { presenter.onSelectDistanceUnit($0) }),
                    title: \.displayName
                )
            }
        }
        .onAppear {
            presenter.onViewAppear(delegate: delegate)
        }
        .onDisappear {
            presenter.onViewDisappear(delegate: delegate)
        }
    }
}

#Preview {
    let container = DevPreview.shared.container()
    let interactor = CoreInteractor(container: container)
    let builder = CoreBuilder(interactor: interactor)
    let delegate = ExerciseSettingsDelegate(exercise: ExerciseModel.mock)

    return RouterView { router in
        builder.exerciseSettingsView(router: router, delegate: delegate)
    }
}

extension CoreBuilder {

    func exerciseSettingsView(router: AnyRouter, delegate: ExerciseSettingsDelegate) -> some View {
        ExerciseSettingsView(
            presenter: ExerciseSettingsPresenter(
                interactor: interactor,
                router: CoreRouter(router: router, builder: self),
                exercise: delegate.exercise
            ),
            delegate: delegate
        )
    }

}

extension CoreRouter {

    func showExerciseSettingsView(delegate: ExerciseSettingsDelegate) {
        router.showScreen(.push) { router in
            builder.exerciseSettingsView(router: router, delegate: delegate)
        }
    }

}
