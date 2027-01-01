//
//  TodayPresenter+TrainingHabit.swift
//  Compound
//
//  What the days they picked to train on change about today.
//

import Foundation

extension TodayPresenter {

    /// Nil with no days picked, and on a break.
    var trainingAgenda: TrainingHabitAgenda? {
        _ = defaultsRevision
        return interactor.trainingAgenda(now: now())
    }

    /// The next workout in the plan, by name.
    var nextInPlan: String? {
        interactor.activeMesocycleRun.flatMap {
            MesocycleSchedule.progress(of: $0, sessions: interactor.workoutSessions, now: now()).next?.dayPlan.name
        }
    }

    /// After a few in a row got away: is it the moment? After a long gap the hello says enough.
    var wrongTimeQuestion: String? {
        guard comeback == nil, let agenda = trainingAgenda, agenda.asksAboutTime else { return nil }
        return String(localized: "Is \(agenda.habit.cueInside) still a good time?")
    }

    func onWrongTimePressed() {
        interactor.trackEvent(event: Event.wrongTimePressed)
        router.showHabitSetUpView(delegate: HabitSetUpDelegate(page: .wrongTime) { [weak self] in
            self?.defaultsRevision += 1
        })
    }
}
