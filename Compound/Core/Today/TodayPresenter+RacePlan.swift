//
//  TodayPresenter+RacePlan.swift
//  Compound
//
//  What the training plan adds to the day.
//

import Foundation

extension TodayPresenter {

    /// Nil with no plan, before it starts and once it is over.
    var racePlanToday: TodayRacePlan? {
        let today = now().dayKey
        guard interactor.isRacePlanOffered, let plan = interactor.racePlan, let week = plan.week(of: today) else { return nil }
        let shown = interactor.shownWeek(week, of: plan)
        let next = plan.week(of: PlanDay.adding(1, to: today))
        return TodayRacePlan(
            shown,
            tomorrow: next?.id == week.id ? shown : next.map { interactor.shownWeek($0, of: plan) },
            today: today,
            thresholds: plan.record.thresholds?.planThresholds ?? PlanThresholds(),
            wording: PlanWording(user: interactor.currentUser),
            hasProposal: interactor.racePlanProposal(today: today) != nil
        )
    }

    func onCardioPressed(_ cardio: TodayCardio) {
        interactor.trackEvent(eventName: "TodayView_Cardio_Pressed", parameters: ["sport": cardio.sport.rawValue], type: .analytic)
        router.showRacePlanSessionView(delegate: cardio.delegate)
    }

    /// Another day of the week, or left out: the sheet has both.
    func onCardioNotTodayPressed(_ cardio: TodayCardio) {
        interactor.trackEvent(eventName: "TodayView_CardioNotToday_Pressed", parameters: ["sport": cardio.sport.rawValue], type: .analytic)
        router.showRacePlanMoveView(delegate: cardio.delegate)
    }

    func onRacePlanWeekPressed(_ plan: TodayRacePlan) {
        interactor.trackEvent(eventName: "TodayView_RacePlanWeek_Pressed", parameters: nil, type: .analytic)
        router.showRacePlanWeekView(weekId: plan.weekId)
    }

    func onRacePlanProposalPressed() {
        interactor.trackEvent(eventName: "TodayView_RacePlanProposal_Pressed", parameters: nil, type: .analytic)
        router.showRacePlanProposalView()
    }
}
