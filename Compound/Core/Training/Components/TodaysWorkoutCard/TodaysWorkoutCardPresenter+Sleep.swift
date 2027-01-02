//
//  TodaysWorkoutCardPresenter+Sleep.swift
//  Compound
//
//  One line on Today's stage after a short night. It changes nothing in the workout, and neither the night nor
//  any answer about it is sent anywhere, so nothing here is tracked.
//

import Foundation

extension TodaysWorkoutCardPresenter {

    /// Only over a workout as planned that waits to be started. One made lighter is settled already.
    var shortNight: ShortNightReading? {
        guard canStart, !isTodayRestDay, !isUnderWay, lightDay != .asked else { return nil }
        return interactor.shortNight(now: Date())
    }

    func loadLastNight() async {
        await interactor.readLastNight(now: Date())
    }

    func onShortNightPressed(_ night: ShortNightReading) {
        router.showShortNightView(night: night) { [weak self] in self?.interactor.answerAboutSleep(.declined) }
    }

    /// The first lighter day is when it is worth asking about, and only that once.
    func offerSleepOnce() {
        guard interactor.canReadSleep, interactor.sleepAnswer == nil else { return }
        interactor.answerAboutSleep(.asked(day: Date()))
    }
}
