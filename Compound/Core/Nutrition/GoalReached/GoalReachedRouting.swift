//
//  GoalReachedRouting.swift
//  Compound
//

import SwiftUI

@MainActor
protocol GoalReachedInteractor: YourPlanInteractor {
    var bodyMeasurements: [BodyMeasurementEntry] { get }
}

extension CoreInteractor: GoalReachedInteractor { }

/// A goal that was reached, for the screens that notice it.
@MainActor
protocol GoalReachedEntryRouter: GlobalRouter {
    func showGoalReachedView()
}

extension CoreRouter: GoalReachedEntryRouter { }

extension CoreBuilder {
    func goalReachedView(router: AnyRouter) -> some View {
        GoalReachedView(presenter: GoalReachedPresenter(interactor: interactor, router: CoreRouter(router: router, builder: self)))
    }
}

extension CoreRouter {
    func showGoalReachedView() {
        router.showScreen(.push) { router in
            builder.goalReachedView(router: router)
        }
    }
}
