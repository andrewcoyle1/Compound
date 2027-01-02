//
//  IntegrationsPresenter+Sleep.swift
//  Compound
//
//  The switch for the line after a short night. Not tracked, as everything about sleep.
//

import SwiftUI

extension IntegrationsPresenter {

    var offersSleepSwitch: Bool { interactor.canReadSleep }

    var readsSleep: Binding<Bool> {
        Binding {
            self.interactor.readsSleep
        } set: { isOn in
            Task { await self.onSleepSwitched(isOn) }
        }
    }

    func onSleepSwitched(_ isOn: Bool) async {
        guard isOn else { return interactor.answerAboutSleep(.declined) }
        do {
            try await interactor.requestSleep()
            interactor.answerAboutSleep(.yes(day: now()))
        } catch {
            router.showSimpleAlert(
                title: String(localized: "Unable to Access Apple Health"), subtitle: String(localized: "Please try again.")
            )
        }
    }
}
