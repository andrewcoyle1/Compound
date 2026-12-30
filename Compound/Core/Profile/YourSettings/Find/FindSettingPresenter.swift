//
//  FindSettingPresenter.swift
//  Compound
//

import SwiftUI

struct FindSettingDelegate {
    /// Words to look for straight away.
    var words: String?
    /// Set only for pictures.
    var mode: FindMode = .point
    var moment: FindMoment?

    var eventParameters: [String: Any]? { ["starts_with_words": words != nil] }
}

enum FindMode: String, CaseIterable, Identifiable {
    case point, justNow, say

    var id: String { rawValue }

    var title: String {
        switch self {
        case .point: String(localized: "Point at It")
        case .justNow: String(localized: "Just Now")
        case .say: String(localized: "Say It")
        }
    }

    var symbol: String {
        switch self {
        case .point: "hand.point.up.left"
        case .justNow: Symbol.history
        case .say: Symbol.search
        }
    }
}

@MainActor
protocol FindSettingInteractor: SettingChangerInteractor {
    var activityNotifications: [ActivityNotificationModel] { get }
}

extension CoreInteractor: FindSettingInteractor { }

@MainActor
protocol FindSettingRouter: SettingsRouter { }

extension CoreRouter: FindSettingRouter { }

@Observable
@MainActor
class FindSettingPresenter {
    private let interactor: FindSettingInteractor
    private let router: FindSettingRouter
    private let log: JustNowLog
    private let search = SettingSearch()
    /// Opens the places, which Settings already knows how to.
    private let onPlace: (SettingPlace) -> Void
    let changer: SettingChanger

    var mode: FindMode
    var scene: FindScene = .workout { didSet { picked = nil } }
    var picked: SettingFind?
    var moment: FindMoment?
    var text: String { didSet { if !text.isEmpty { mode = .say } } }

    /// Things people say, not names of ours.
    static var examples: [String] {
        [String(localized: "too loud"), String(localized: "pounds"), String(localized: "rest longer"), String(localized: "who sees me")]
    }

    init(
        interactor: FindSettingInteractor, router: FindSettingRouter, delegate: FindSettingDelegate,
        log: JustNowLog = .shared, onPlace: @escaping (SettingPlace) -> Void
    ) {
        self.interactor = interactor
        self.router = router
        self.log = log
        self.onPlace = onPlace
        changer = SettingChanger(interactor: interactor, router: router)
        mode = delegate.words == nil ? delegate.mode : .say
        moment = delegate.moment
        text = delegate.words ?? ""
    }

    func onViewAppear(delegate: FindSettingDelegate) {
        changer.onAppear()
        interactor.trackEvent(eventName: "FindSettingView_Appear", parameters: delegate.eventParameters, type: .analytic)
    }

    var unit: String {
        changer.value(.weight) == .option(WeightUnitPreference.pounds.rawValue)
            ? WeightUnitPreference.pounds.abbreviation : WeightUnitPreference.kilograms.abbreviation
    }

    // MARK: - Say it

    var isSearching: Bool { !text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty }

    var results: SettingResults { search.results(for: text) }

    // MARK: - Just now

    struct Happened: Identifiable, Equatable {
        let key: SettingKey
        let title: String
        let date: Date

        var id: String { key.rawValue }
    }

    /// What the app did by itself in the last day, newest first.
    func justNow(now: Date = .now) -> [Happened] {
        let own = log.events(now: now).map { event in
            switch event.kind {
            case .beeped: Happened(key: .restSound, title: String(localized: "Beeped"), date: event.date)
            case .buzzed: Happened(key: .restTap, title: String(localized: "Buzzed"), date: event.date)
            case .keptScreenOn: Happened(key: .screenOn, title: String(localized: "Kept the screen on"), date: event.date)
            }
        }
        let dayAgo = now.addingTimeInterval(-24 * 60 * 60)
        var fromFriends: [Happened] = []
        for notification in interactor.activityNotifications.sorted(by: { $0.dateCreated > $1.dateCreated }) where notification.dateCreated > dayAgo {
            guard let key = SettingKey.allCases.first(where: { $0.alert == notification.type }), !fromFriends.contains(where: { $0.key == key }) else { continue }
            fromFriends.append(Happened(key: key, title: key.title, date: notification.dateCreated))
        }
        return (own + fromFriends).sorted { $0.date > $1.date }
    }

    func onStopPressed(_ key: SettingKey) {
        changer.set(key, to: .flag(changer.value(key) == .flag(false)))
    }

    // MARK: - Elsewhere

    func onPlacePressed(_ place: SettingPlace) { onPlace(place) }

    /// What they typed goes in the mail, where they can read it before they send it.
    var mail: URL? {
        var parts = URLComponents()
        parts.scheme = "mailto"
        parts.path = Constants.supportEmail
        parts.queryItems = [
            URLQueryItem(name: "subject", value: String(localized: "A setting I can't find")),
            URLQueryItem(name: "body", value: text)
        ]
        return parts.url
    }

    func onTellUsPressed() {
        interactor.trackEvent(eventName: "FindSettingView_TellUs_Press", parameters: nil, type: .analytic)
        guard let mail, UIApplication.shared.canOpenURL(mail) else {
            router.showSimpleAlert(
                title: String(localized: "Unable to Open Mail"),
                subtitle: String(localized: "Email \(Constants.supportEmail) and we will get back to you.")
            )
            return
        }
        UIApplication.shared.open(mail)
    }
}
