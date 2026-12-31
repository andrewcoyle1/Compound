//
//  IntegrationsPresenter+Health.swift
//  Compound
//
//  Whether Apple Health still sends anything. It never says that it was switched off, so all there is to go
//  by is that steps came and then stopped.
//

import SwiftUI

enum HealthConnection: Equatable {
    /// Nothing ever came.
    case never
    case sending(last: Date)
    case silent(since: Date)
}

extension IntegrationsPresenter {

    /// Steps come every day a phone is carried, so this long without any is worth a word. Compound's own choice.
    static let silentDays = 3

    var health: HealthConnection {
        let last = interactor.stepsHistory
            .filter { $0.deletedAt == nil && $0.source == .healthkit && $0.number > 0 }
            .map(\.date).max()
        guard let last else { return .never }
        let calendar = Calendar.current
        let days = calendar.dateComponents([.day], from: calendar.startOfDay(for: last), to: calendar.startOfDay(for: now())).day ?? 0
        return days >= Self.silentDays ? .silent(since: last) : .sending(last: last)
    }

    /// "Since Sunday", or the date once that could be any Sunday.
    func since(_ date: Date) -> String {
        let isThisWeek = now().timeIntervalSince(date) < 6 * 86_400
        let day = isThisWeek ? date.formatted(.dateTime.weekday(.wide)) : date.formatted(.dateTime.day().month(.wide))
        return String(localized: "Since \(day)")
    }

    func onHealthConnectPressed() {
        interactor.trackEvent(eventName: "IntegrationsView_HealthConnect_Start", parameters: nil, type: .analytic)
        Task {
            if interactor.canRequestHealthDataAuthorisation() {
                do {
                    try await interactor.requestHealthKitAuthorisation(for: .steps)
                } catch {
                    interactor.trackEvent(event: Event.healthConnectFail(error: error))
                    router.showSimpleAlert(
                        title: String(localized: "Unable to Access Apple Health"),
                        subtitle: String(localized: "Allow step access in the Apple Health app to sync your steps.")
                    )
                    return
                }
            }
            await interactor.syncStepsFromHealthKit(fromScratch: true)
        }
    }

    func onOpenHealthPressed() {
        interactor.trackEvent(eventName: "IntegrationsView_OpenHealth", parameters: nil, type: .analytic)
        guard let url = URL(string: "x-apple-health://") else { return }
        UIApplication.shared.open(url)
    }

    func onWeighInPressed() { router.showLogWeightView() }
}
