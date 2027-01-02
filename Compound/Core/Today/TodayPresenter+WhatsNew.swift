//
//  TodayPresenter+WhatsNew.swift
//  Compound
//
//  The news of a new version, and the tip about the widget, which waits for it.
//

import Foundation

extension TodayPresenter {

    /// It waits while a workout is running, and comes back after.
    var whatsNews: WhatsNews? {
        interactor.activeSession == nil ? interactor.whatsNews(now: now()) : nil
    }

    func onWhatsNewShown() { interactor.noteWhatsNewShown(now: now()) }

    func onWhatsNewPressed(_ news: WhatsNews) {
        interactor.markWhatsNewTold()
        router.showWhatsNewView(delegate: WhatsNewDelegate(news: news))
    }

    func onWhatsNewClosed() { interactor.markWhatsNewTold() }

    // MARK: - The tip about the widget

    func timesForTip(_ meal: MealLogModel) -> Int? {
        homeScreenLogTip.flatMap { $0.mealId == meal.mealId ? $0.times : nil }
    }

    func updateHomeScreenLogTip(for meal: MealLogModel) async {
        var times: Int?
        if interactor.forcedTip == .homeScreenLog {
            times = DaySnapshot.fewestTimes
        } else if interactor.mayOfferTips(now: now()), interactor.activeSession == nil, whatsNews == nil {
            times = TipRules.timesForHomeScreenLog(meal: meal, meals: interactor.userMeals, hasWidget: false, now: now())
            // Asked last, because the system takes a moment to answer.
            if times != nil, await interactor.hasWhatsNextWidget() { times = nil }
        }
        interactor.setTip(.homeScreenLog, isDue: times != nil)
        homeScreenLogTip = times.map { (meal.mealId, $0) }
    }

    func onHowToAddWidgetPressed() {
        interactor.retireTip(.homeScreenLog)
        router.showAddWidgetView()
    }
}
