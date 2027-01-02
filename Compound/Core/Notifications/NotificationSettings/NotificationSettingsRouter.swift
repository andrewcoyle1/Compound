//
//  NotificationSettingsRouter.swift
//  Compound
//
//  Created by Andrew Coyle on 29/09/2026.
//

@MainActor
protocol NotificationSettingsRouter: GlobalRouter {
    /// A reminder that needs a day or a time is asked for on the page that picks it.
    func showHabitSetUpView(delegate: HabitSetUpDelegate)
    func showHabitHelpView(delegate: HabitHelpDelegate)
}

extension CoreRouter: NotificationSettingsRouter { }
