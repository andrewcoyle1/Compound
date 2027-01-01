//
//  PlanPickView.swift
//  Compound
//

import SwiftUI

/// The plans to start a new one from.
struct PlanPickDelegate {
    enum Kind { case readyMade, yours }

    let kind: Kind
    var onComplete: (@Sendable () -> Void)?
}

struct PlanPickView: View {
    /// The page before it has the same rules, so they share a presenter class. Each has its own, because
    /// a screen opened with the first page's router would land behind this one.
    @State var presenter: CreateMesocyclePresenter
    let kind: PlanPickDelegate.Kind

    var body: some View {
        switch kind {
        case .readyMade:
            PlanPage(title: String(localized: "Ready Made"), subtitle: String(localized: "look at one before you start it")) {
                PlateGrid {
                    if let program = presenter.recommendedProgram { readyMade(program) }
                    ForEach(presenter.otherPrograms) { readyMade($0) }
                }
            }
        case .yours:
            PlanPage(title: String(localized: "One of Yours"), subtitle: String(localized: "the one you pick stays as it is")) {
                PlateGrid {
                    ForEach(presenter.yours) { mesocycle in
                        plate(mesocycle) { presenter.onYoursPicked(mesocycle) }
                    }
                }
            }
        }
    }

    private func readyMade(_ mesocycle: Mesocycle) -> some View {
        plate(mesocycle) { presenter.onProgramPressed(mesocycle) }
            .accessibilityIdentifier("CreateProgram.program.\(mesocycle.id)")
    }

    private func plate(_ mesocycle: Mesocycle, action: @escaping () -> Void) -> some View {
        LibraryPlate(
            title: mesocycle.name,
            pictures: ExercisePicture.few(of: mesocycle.workoutTemplates.compactMap(\.exercises.first).map(\.exercise)),
            figure: String(localized: "\(presenter.workoutsPerMicrocycle(of: mesocycle)) workouts"),
            detail: presenter.detail(of: mesocycle),
            action: action
        )
    }
}

extension CoreBuilder {
    func planPickView(router: AnyRouter, delegate: PlanPickDelegate) -> some View {
        PlanPickView(
            presenter: CreateMesocyclePresenter(
                interactor: interactor,
                router: CoreRouter(router: router, builder: self),
                delegate: CreateMesocycleDelegate(onComplete: delegate.onComplete)
            ),
            kind: delegate.kind
        )
    }
}

extension CoreRouter {
    func showPlanPickView(delegate: PlanPickDelegate) {
        router.showScreen(.push) { router in
            builder.planPickView(router: router, delegate: delegate)
        }
    }
}

#Preview {
    let builder = CoreBuilder(interactor: CoreInteractor(container: DevPreview.shared.container()))
    RouterView { router in
        builder.planPickView(router: router, delegate: PlanPickDelegate(kind: .readyMade))
    }
}
