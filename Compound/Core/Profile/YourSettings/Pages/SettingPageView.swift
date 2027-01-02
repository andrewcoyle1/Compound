//
//  SettingPageView.swift
//  Compound
//
//  The settings that belong together, each with its control on it. There is no further screen behind them.
//

import SwiftUI

struct SettingPageDelegate {
    var page: SettingPage

    var eventParameters: [String: Any]? { ["page": page.rawValue] }
}

@MainActor
protocol SettingPageRouter: SettingChangerRouter { }

extension CoreRouter: SettingPageRouter { }

@Observable
@MainActor
class SettingPagePresenter {
    private let interactor: SettingChangerInteractor
    private let router: SettingPageRouter
    let changer: SettingChanger

    init(interactor: SettingChangerInteractor, router: SettingPageRouter) {
        self.interactor = interactor
        self.router = router
        changer = SettingChanger(interactor: interactor, router: router)
    }

    func onViewAppear(delegate: SettingPageDelegate) {
        changer.onAppear()
        interactor.trackEvent(eventName: "SettingPageView_Appear", parameters: delegate.eventParameters, type: .analytic)
    }

    /// iPhone won't let us send any of these.
    func isBellOff(_ page: SettingPage) -> Bool {
        (page == .reminders || page == .friends) && changer.isBellOff
    }

    func onOpenPhoneSettingsPressed() {
        guard let url = URL(string: UIApplication.openNotificationSettingsURLString) else { return }
        UIApplication.shared.open(url)
    }

    func note(_ page: SettingPage) -> String? {
        switch page {
        case .units:
            String(localized: "Everything you logged stays as it was. Only the way it is written changes.")
        case .rest:
            String(localized: "A rest set on an exercise or in your plan still comes first.")
        case .week:
            String(localized: "These are asked in your week's story, once a week.")
        case .feedback:
            String(localized: "For this phone only. Sounds mix with your music and follow the silent switch. The sound when a rest ends has its own switch, under Train.")
        case .restEnds, .nextWeight, .foodSearch, .friends, .reminders, .coach:
            nil
        }
    }
}

struct SettingPageView: View {
    @State var presenter: SettingPagePresenter
    let delegate: SettingPageDelegate

    var body: some View {
        PlanPage(title: delegate.page.title, subtitle: "") {
            if presenter.isBellOff(delegate.page) { BellOffPlate { presenter.onOpenPhoneSettingsPressed() } }
            ForEach(delegate.page.keys) { key in
                SettingCard(key: key, changer: presenter.changer)
            }
            if let note = presenter.note(delegate.page) {
                Text(verbatim: note).plateFont(.note).foregroundStyle(.inkSecondary)
            }
        }
        .onAppear { presenter.onViewAppear(delegate: delegate) }
    }
}

/// The iPhone's own switch is off, which none of ours can get past.
struct BellOffPlate: View {
    let action: () -> Void

    var body: some View {
        EmptyPlate(
            title: String(localized: "Your iPhone says no"),
            detail: String(localized: "Notifications from Compound are off in the iPhone's Settings, so none of these arrive. Your choices are kept."),
            actionTitle: String(localized: "Open iPhone Settings"),
            action: action
        )
    }
}

extension CoreBuilder {
    func settingPageView(router: AnyRouter, delegate: SettingPageDelegate) -> some View {
        SettingPageView(
            presenter: SettingPagePresenter(interactor: interactor, router: CoreRouter(router: router, builder: self)),
            delegate: delegate
        )
    }
}

extension CoreRouter {
    func showSettingPageView(delegate: SettingPageDelegate) {
        router.showScreen(.push) { router in
            builder.settingPageView(router: router, delegate: delegate)
        }
    }
}

#Preview("Rest") {
    let builder = CoreBuilder(interactor: CoreInteractor(container: DevPreview.shared.container()))
    RouterView { router in
        builder.settingPageView(router: router, delegate: SettingPageDelegate(page: .rest))
    }
}

#Preview("Units") {
    let builder = CoreBuilder(interactor: CoreInteractor(container: DevPreview.shared.container()))
    RouterView { router in
        builder.settingPageView(router: router, delegate: SettingPageDelegate(page: .units))
    }
}
