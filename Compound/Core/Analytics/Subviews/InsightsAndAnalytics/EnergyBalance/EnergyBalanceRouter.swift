//
//  EnergyBalanceRouter.swift
//  Compound
//
//  Created by Cursor on 07/02/2026.
//

import SwiftUI

@MainActor
protocol EnergyBalanceRouter: YourPlanEntryRouter, AskCoachRouter {
    func showAddMealView(delegate: AddMealDelegate)
    func showLogWeightView()
    /// Asks whether a day with little logged was everything.
    func showFoodDayView(day: Date)
    func showBalancePlanView(presenter: EnergyBalancePresenter)
    func showBalanceScaleView(presenter: EnergyBalancePresenter)
    /// Both are pages of this presenter, so its own screen stays.
    func dismissLastScreen()
}

extension CoreRouter: EnergyBalanceRouter {

    func showFoodDayView(day: Date) {
        let presenter = HabitsPresenter(interactor: builder.interactor, router: self)
        presenter.ask(about: day)
        router.showScreen(.push) { _ in HabitDayView(presenter: presenter) }
    }

    func showBalancePlanView(presenter: EnergyBalancePresenter) {
        router.showScreen(.push) { _ in BalancePlanView(presenter: presenter) }
    }

    func showBalanceScaleView(presenter: EnergyBalancePresenter) {
        router.showScreen(.push) { _ in BalanceScaleView(presenter: presenter) }
    }
}
