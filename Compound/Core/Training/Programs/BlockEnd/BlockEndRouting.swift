//
//  BlockEndRouting.swift
//  Compound
//

import SwiftUI

@MainActor
protocol BlockEndInteractor: GlobalInteractor {
    var endedBlock: EndedBlock? { get }
    var finishedBlocks: [FinishedBlock] { get }
    var workoutSessions: [WorkoutSessionModel] { get }
    var mesocycles: [Mesocycle] { get }
    func startAfterBlock(_ choice: BlockEndChoice, now: Date) async throws -> Macrocycle?
    func putBackMacrocycle(_ before: Macrocycle) async throws

    // A break before it.
    var planBreakUntil: Date? { get }
    func allowsReminders() async -> Bool
    func startPlanBreak(until date: Date, next: String?) async

    // The first workout of what comes next.
    func getPreference(templateId: String) -> ExerciseUnitPreference
    func plannedSession(for template: WorkoutTemplateModel, in mesocycleId: String?, microcycleIndex: Int?) async throws -> WorkoutSessionModel
    func deloadRounding(for exercise: WorkoutExerciseModel) -> (Double) -> Double
}

extension CoreInteractor: BlockEndInteractor { }

/// A block that is done, for the screens that lead to it.
@MainActor
protocol BlockEndEntryRouter: GlobalRouter {
    func showBlockEndView()
}

@MainActor
protocol BlockEndRouter: GlobalRouter {
    /// What comes next, on the same presenter.
    func showBlockNextView(presenter: BlockEndPresenter)
    func showPlanBreakView(presenter: BlockEndPresenter)
    func showMesocycleLibraryView()
    func dismissScreen()
}

extension CoreRouter: BlockEndRouter, BlockEndEntryRouter { }

extension CoreBuilder {
    func blockEndView(router: AnyRouter) -> some View {
        BlockEndView(presenter: BlockEndPresenter(interactor: interactor, router: CoreRouter(router: router, builder: self)))
    }

    func finishedBlocksView(router: AnyRouter) -> some View {
        FinishedBlocksView(interactor: interactor)
    }
}

extension CoreRouter {
    func showBlockEndView() {
        router.showScreen(.push) { router in
            builder.blockEndView(router: router)
        }
    }

    func showBlockNextView(presenter: BlockEndPresenter) {
        router.showScreen(.push) { _ in
            BlockNextView(presenter: presenter)
        }
    }

    /// On top of "what's next", which asks with the first page's router.
    func showPlanBreakView(presenter: BlockEndPresenter) {
        router.showScreen(.push, location: .append) { _ in
            PlanBreakView(presenter: presenter)
        }
    }

    func showFinishedBlocksView() {
        router.showScreen(.push) { router in
            builder.finishedBlocksView(router: router)
        }
    }
}
