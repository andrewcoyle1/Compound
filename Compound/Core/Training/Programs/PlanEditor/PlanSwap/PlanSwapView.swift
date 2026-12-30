//
//  PlanSwapView.swift
//  Compound
//

import SwiftUI

/// Another exercise for one place in a plan, with what the swap does to the muscles it trains.
struct PlanSwapView: View {
    @State var presenter: PlanSwapPresenter

    var body: some View {
        PlanPage(
            title: String(localized: "Swap \(presenter.exercise?.exercise.name ?? "")"),
            subtitle: String(localized: "in \(presenter.day?.name ?? "")")
        ) {
            if presenter.offersOneRound {
                SegmentPills(options: PlanSwapPresenter.Lasting.allCases, selection: $presenter.lasting, title: presenter.title)
            }
            PlateGrid {
                ForEach(presenter.choices) { choice in
                    let isPicked = choice.id == presenter.pickedId
                    Button { presenter.onPicked(choice) } label: {
                        ArtPlate(
                            title: choice.exercise.name,
                            figure: presenter.targets,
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
                AddPlate(title: String(localized: "Another One"), symbol: Symbol.search) { presenter.onAnotherPressed() }
            }
            if let effect = presenter.effect {
                ProgressNote(
                    symbol: Symbol.muscleGroup,
                    title: effect,
                    detail: String(localized: "Your \(presenter.exercise?.exercise.name ?? "") history is kept, and comes back if you swap back."),
                    method: .plannedSetsPerMuscle
                )
            }
        }
        .footAction(
            presenter.picked.map { String(localized: "Swap to \($0.exercise.name)") } ?? String(localized: "Swap"),
            symbol: Symbol.swap,
            isEnabled: presenter.picked != nil
        ) { presenter.onSwapPressed() }
        .reducedMotionAnimation(.plate, value: presenter.choices)
        .onAppear { presenter.onViewAppear() }
    }
}

extension CoreBuilder {
    func planSwapView(router: AnyRouter, delegate: PlanExerciseDelegate) -> some View {
        PlanSwapView(presenter: PlanSwapPresenter(
            interactor: interactor,
            router: CoreRouter(router: router, builder: self),
            delegate: delegate
        ))
    }
}

extension CoreRouter {
    func showPlanSwapView(delegate: PlanExerciseDelegate) {
        router.showScreen(.push) { router in
            builder.planSwapView(router: router, delegate: delegate)
        }
    }
}

#Preview {
    let builder = CoreBuilder(interactor: CoreInteractor(container: DevPreview.shared.container()))
    let editor = PlanEditor(interactor: builder.interactor, plan: .mock, isNew: false)
    let day = editor.plan.workoutTemplates[0]
    RouterView { router in
        builder.planSwapView(router: router, delegate: PlanExerciseDelegate(editor: editor, dayId: day.id, slotId: day.exercises[0].id))
    }
}
