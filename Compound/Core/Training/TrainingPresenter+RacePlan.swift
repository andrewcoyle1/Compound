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
            return RacePlanEntry(title: String(localized: "Train for a Race"), detail: String(localized: "Your swims, rides and runs, week by week"))
        }
        let wording = PlanWording(user: interactor.currentUser)
        let detail = plan.nextRace(from: Date().dayKey).map { "\($0.distance.title), \(wording.date($0.day))" }
        return RacePlanEntry(title: String(localized: "Your Training Plan"), detail: detail ?? String(localized: "Your races are done"))
    }

    /// A plan that can't be read here opens its own screen, which says so.
    func onRacePlanPressed() {
        interactor.trackEvent(eventName: "TrainingView_RacePlan_Pressed", parameters: nil, type: .analytic)
        router.showRacePlanView()
    }
}
