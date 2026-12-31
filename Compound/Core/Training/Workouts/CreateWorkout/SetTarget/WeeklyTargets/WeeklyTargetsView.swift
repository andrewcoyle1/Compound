import SwiftUI

struct WeeklyTargetsDelegate {
    /// The exercise as the editor holds it when the screen opens. The screen is the only editor of
    /// its variations while it is open, so it keeps its own copy and hands each change back rather
    /// than reading a binding.
    let exercise: WorkoutTemplateExercise
    let onChange: @MainActor ([MicrocycleSetTargets]) -> Void
}

struct WeeklyTargetsView: View {

    @State var presenter: WeeklyTargetsPresenter

    var body: some View {
        PlanPage(title: String(localized: "Targets by Round"), subtitle: presenter.exerciseName) {
            Text(presenter.summary).plateFont(.body).foregroundStyle(.inkSecondary)
            ForEach(presenter.variations) { variation in
                PlateRows {
                    StepRow(
                        title: presenter.weekTitle(variation),
                        canDecrease: presenter.canStep(variation, by: -1),
                        canIncrease: presenter.canStep(variation, by: 1)
                    ) { presenter.onStep(variation, by: $0) }
                    TapRow(title: String(localized: "Targets"), detail: presenter.setsTitle(variation)) {
                        presenter.onVariationPressed(variation)
                    }
                    TapRow(title: String(localized: "Delete"), symbol: Symbol.delete, role: .destructive) {
                        presenter.onDeletePressed(variation)
                    }
                }
            }
            if presenter.canAddVariation {
                AddPlate(title: String(localized: "Add a Round")) { presenter.onAddVariationPressed() }
                    .accessibilityIdentifier("WeeklyTargets.add")
            }
            Text("Each round's targets apply from that round until the next one listed.")
                .plateFont(.note)
                .foregroundStyle(.inkSecondary)
        }
        .reducedMotionAnimation(.plate, value: presenter.variations.map(\.id))
        .onAppear {
            presenter.onViewAppear()
        }
    }
}

extension CoreBuilder {

    func weeklyTargetsView(router: AnyRouter, delegate: WeeklyTargetsDelegate) -> some View {
        WeeklyTargetsView(
            presenter: WeeklyTargetsPresenter(
                interactor: interactor,
                router: CoreRouter(router: router, builder: self),
                delegate: delegate
            )
        )
    }

}

extension CoreRouter {

    func showWeeklyTargetsView(delegate: WeeklyTargetsDelegate) {
        router.showScreen(.push) { router in
            builder.weeklyTargetsView(router: router, delegate: delegate)
        }
    }

}

#Preview {
    let container = DevPreview.shared.container()
    let builder = CoreBuilder(interactor: CoreInteractor(container: container))
    var exercise = WorkoutTemplateExercise.mock
    exercise.setTargetsByMicrocycle = [
        MicrocycleSetTargets(fromMicrocycle: 2, setTargets: [SetTarget(setNumber: 1), SetTarget(setNumber: 2)]),
        MicrocycleSetTargets(fromMicrocycle: 9, setTargets: [SetTarget(setNumber: 1), SetTarget(setNumber: 2), SetTarget(setNumber: 3)])
    ]
    let delegate = WeeklyTargetsDelegate(exercise: exercise, onChange: { _ in })

    return RouterView { router in
        builder.weeklyTargetsView(router: router, delegate: delegate)
    }
}
