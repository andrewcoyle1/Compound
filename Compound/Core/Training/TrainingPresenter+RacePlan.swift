//
//  TrainingPresenter+RacePlan.swift
//  Compound
//

import Foundation

extension TrainingPresenter {

    struct RacePlanEntry: Equatable {
        let title: String
        let detail: String
    }

    /// The way to the training plan, or to making one. Nil while it is switched off.
    var racePlanEntry: RacePlanEntry? {
        guard interactor.isRacePlanOffered else { return nil }
        guard let plan = interactor.racePlan else {
            return RacePlanEntry(title: String(localized: "Make a Training Plan"), detail: String(localized: "Your swims, rides and runs, week by week"))
        }
        let wording = PlanWording(user: interactor.currentUser)
        let today = Date().dayKey
        let detail: String
        if let race = plan.nextRace(from: today) {
            detail = "\(race.distance.title), \(wording.date(race.day))"
        } else if plan.isForRace {
            detail = String(localized: "Your races are done")
        } else if plan.isOver(on: today) {
            detail = String(localized: "Your year is done")
        } else if let week = plan.week(of: today) {
            detail = String(localized: "\(wording.hours(week.week.minutes)) hours planned this week")
        } else {
            detail = String(localized: "Starts \(wording.date(plan.weeks[plan.place(on: today)].week.monday))")
        }
        return RacePlanEntry(title: String(localized: "Your Training Plan"), detail: detail)
    }

    /// A plan that can't be read here opens its own screen, which says so.
    func onRacePlanPressed() {
        interactor.trackEvent(eventName: "TrainingView_RacePlan_Pressed", parameters: nil, type: .analytic)
        router.showRacePlanView()
    }
}
