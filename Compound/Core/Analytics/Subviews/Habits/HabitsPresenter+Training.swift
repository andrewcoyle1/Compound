//
//  HabitsPresenter+Training.swift
//  Compound
//
//  The days they picked to train on, who they are becoming, and the spare weeks they hold.
//

import Foundation

extension HabitsPresenter {

    /// "After work" and "Mon, Wed, and Fri, reminder on"
    var trainingPlan: (title: String, detail: String)? {
        interactor.trainingHabit.map { habit in
            let days = habit.dayNames()
            return (habit.cue, habit.reminds ? String(localized: "\(days), reminder on") : String(localized: "\(days), reminder off"))
        }
    }

    var identity: String? { interactor.trainingHabit?.identity }

    /// Nothing asks any of this before the first workout is done.
    var offersTrainingPlan: Bool { trainingPlan == nil && log.first(.trained) != nil }

    var spares: (title: String, detail: String) {
        let streak = interactor.weeklyStreak
        let title = streak.spares > 0 ? String(localized: "\(streak.spares) spare weeks") : String(localized: "No spare week yet")
        guard let left = streak.weeksToNextSpare else { return (title, String(localized: "As many as you can hold.")) }
        return (title, String(localized: "The next comes at \(streak.weeks + left) weeks."))
    }

    func onTrainingPlanPressed(_ page: HabitSetUpPage) {
        interactor.trackEvent(event: Event.trainingPlanPressed)
        router.showHabitSetUpView(delegate: HabitSetUpDelegate(page: page) { [weak self] in self?.reload() })
    }
}
