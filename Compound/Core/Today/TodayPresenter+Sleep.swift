//
//  TodayPresenter+Sleep.swift
//  Compound
//
//  Asking once whether Compound may read how long they slept. Nothing here is tracked: what somebody says
//  about their sleep stays on the phone.
//

import Foundation

extension TodayPresenter {

    /// For the day it is asked. Left alone, it goes, and isn't asked again.
    var offersSleep: Bool {
        guard interactor.canReadSleep, case .asked(let day) = interactor.sleepAnswer else { return false }
        return Calendar.current.isDate(day, inSameDayAs: now())
    }

    /// What was just switched on, for the rest of that day.
    var saysSleepIsOn: Bool {
        guard case .yes(let day) = interactor.sleepAnswer else { return false }
        return Calendar.current.isDate(day, inSameDayAs: now())
    }

    func onReadSleepPressed() async {
        isAskingForSleep = true
        defer { isAskingForSleep = false }
        do {
            // Apple Health doesn't say what was picked on its sheet, so neither do we.
            try await interactor.requestSleep()
            interactor.answerAboutSleep(.yes(day: now()))
            await interactor.readLastNight(now: now())
        } catch {
            router.showSimpleAlert(
                title: String(localized: "Unable to Access Apple Health"), subtitle: String(localized: "Please try again.")
            )
        }
    }

    func onNoSleepPressed() { interactor.answerAboutSleep(.declined) }
}
