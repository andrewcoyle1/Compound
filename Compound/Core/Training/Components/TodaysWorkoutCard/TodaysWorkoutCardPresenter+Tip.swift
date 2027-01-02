//
//  TodaysWorkoutCardPresenter+Tip.swift
//  Compound
//

import Foundation

extension TodaysWorkoutCardPresenter {

    /// Only over the button it points at, and after the news of a new version.
    var isLighterTipDue: Bool {
        if interactor.forcedTip == .lighterDay { return true }
        let now = Date()
        guard canStart, !isUnderWay, offersLighter, interactor.activeSession == nil, interactor.mayOfferTips(now: now),
              interactor.whatsNews(now: now) == nil else { return false }
        let hasAsked = interactor.lighterAsk.map { $0.isWhole != true } ?? false
        return TipRules.isLighterDayDue(skips: interactor.activeMesocycleRun?.skips ?? [], hasAskedForLighter: hasAsked, now: now)
    }

    func updateLighterTip() {
        showsLighterTip = isLighterTipDue
        interactor.setTip(.lighterDay, isDue: showsLighterTip)
    }
}
