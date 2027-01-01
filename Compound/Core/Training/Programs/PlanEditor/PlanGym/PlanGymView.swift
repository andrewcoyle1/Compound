//
//  PlanGymView.swift
//  Compound
//

import SwiftUI

/// A workout at a gym that hasn't everything it needs: what takes each exercise's place there, and only
/// there.
struct PlanGymView: View {
    @State var presenter: PlanGymPresenter

    var body: some View {
        PlanPage(title: presenter.dayName, subtitle: String(localized: "at \(presenter.gym.name)")) {
            ProgressNote(
                symbol: Symbol.gym,
                title: presenter.title,
                detail: String(localized: "They’re swapped only when you train there. Your block stays as it is, and the swaps are kept on this phone.")
            )
            PlateGrid {
                ForEach(presenter.exercises) { slot in
                    if presenter.canDo(slot) {
                        plate(slot, shows: slot.exercise, surface: .surface)
                    } else {
                        Menu { menu(slot) } label: {
                            plate(slot, shows: presenter.picked[slot.id] ?? slot.exercise, surface: presenter.picked[slot.id] == nil ? .missing : .picked)
                        }
                        .buttonStyle(.platePress)
                        .accessibilityHint("Picks another")
                    }
                }
            }
            if presenter.hasKept {
                Button("Stop Swapping Here", systemImage: Symbol.close) { presenter.onStopPressed() }.buttonStyle(PlateCanvasStyle())
            }
        }
        .footAction(String(localized: "Use These at \(presenter.gym.name)"), symbol: Symbol.selected, isEnabled: !presenter.picked.isEmpty) {
            presenter.onUsePressed()
        }
        .onAppear { presenter.onViewAppear() }
    }

    private func plate(_ slot: WorkoutTemplateExercise, shows exercise: ExerciseModel, surface: PlateSurface) -> some View {
        ArtPlate(
            title: exercise.name,
            figure: presenter.targets(slot),
            detail: presenter.detail(slot),
            imageName: Constants.exerciseImageName(for: exercise),
            focus: MuscleFocus(exercise),
            surface: surface
        )
    }

    @ViewBuilder
    private func menu(_ slot: WorkoutTemplateExercise) -> some View {
        ForEach(presenter.choices(for: slot)) { choice in
            Button {
                presenter.onPicked(choice.exercise, for: slot)
            } label: {
                Text(verbatim: choice.exercise.name)
                Text(verbatim: choice.detail)
            }
        }
        Button("Another One", systemImage: Symbol.search) { presenter.onAnotherPressed(for: slot) }
    }
}

extension CoreBuilder {
    func planGymView(router: AnyRouter, delegate: PlanGymDelegate) -> some View {
        PlanGymView(presenter: PlanGymPresenter(interactor: interactor, router: CoreRouter(router: router, builder: self), delegate: delegate))
    }
}

extension CoreRouter {
    func showPlanGymView(delegate: PlanGymDelegate) {
        router.showScreen(.push) { router in
            builder.planGymView(router: router, delegate: delegate)
        }
    }
}

#Preview {
    let builder = CoreBuilder(interactor: CoreInteractor(container: DevPreview.shared.container()))
    let editor = PlanEditor(interactor: builder.interactor, plan: .mock, isNew: false)
    let gym = GymProfileModel(authorId: "sample", name: "Hotel Gym")
    return RouterView { router in
        builder.planGymView(router: router, delegate: PlanGymDelegate(editor: editor, dayId: editor.plan.workoutTemplates[0].id, gym: gym))
    }
}
