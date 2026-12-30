//
//  CoachSettingsView.swift
//  Compound
//
//  The coach's settings: whether the app offers it, and its chats.
//

import SwiftUI

@Observable
@MainActor
class CoachSettingsPresenter {

    private let interactor: CoachInteractor
    private let router: CoachRouter

    init(interactor: CoachInteractor, router: CoachRouter) {
        self.interactor = interactor
        self.router = router
    }

    var isPremium: Bool { interactor.isPremium }
    var isOn: Bool { interactor.coachIsOn }

    func onViewAppear() {
        interactor.trackScreenEvent(event: Event.onAppear)
    }

    func onIsOnChanged(_ isOn: Bool) {
        guard isOn != self.isOn else { return }
        interactor.trackEvent(event: Event.toggled(isOn: isOn))
        Task {
            do {
                try await interactor.coachSetIsOn(isOn)
            } catch {
                interactor.trackEvent(event: Event.toggleFail(error: error))
                router.showFailure(String(localized: "Unable to Save Settings"), error: error)
            }
        }
    }

    func onPremiumPressed() {
        router.showPaywall(isOnboarding: false)
    }

    func onChatsPressed() {
        router.showCoachChatsView(delegate: CoachChatsDelegate())
    }

    enum Event: LoggableEvent {
        case onAppear
        case toggled(isOn: Bool)
        case toggleFail(error: Error)

        var eventName: String {
            switch self {
            case .onAppear: return "CoachSettingsView_Appear"
            case .toggled: return "SettingsView_Coach_Toggle"
            case .toggleFail: return "SettingsView_Coach_Toggle_Fail"
            }
        }

        var parameters: [String: Any]? {
            switch self {
            case .onAppear: return nil
            case .toggled(let isOn): return ["enabled": isOn]
            case .toggleFail(let error): return error.eventParameters
            }
        }

        var type: LogType {
            if case .toggleFail = self { return .severe }
            return .analytic
        }
    }
}

struct CoachSettingsView: View {

    @State var presenter: CoachSettingsPresenter

    var body: some View {
        List {
            Section {
                if presenter.isPremium {
                    ListRowToggle(
                        title: "AI Coach", systemImage: Symbol.coach,
                        isOn: Binding(get: { presenter.isOn }, set: { presenter.onIsOnChanged($0) })
                    )
                } else {
                    ListRowButton(title: "AI Coach", systemImage: Symbol.coach, accessory: .value(String(localized: "Premium"))) {
                        presenter.onPremiumPressed()
                    }
                }
                // Here whether it is on or not: deleting the chats and withdrawing permission are behind it.
                ListRowButton(title: "Chats", systemImage: Symbol.history) {
                    presenter.onChatsPressed()
                }
            } footer: {
                Text("Shows the coach on Today and Ask Coach on other screens. Turning it off keeps your chats.")
            }
        }
        .navigationTitle("Coach")
        .navigationBarTitleDisplayMode(.inline)
        .onAppear { presenter.onViewAppear() }
    }
}

extension CoreBuilder {
    func coachSettingsView(router: AnyRouter) -> some View {
        CoachSettingsView(presenter: CoachSettingsPresenter(
            interactor: interactor,
            router: CoreRouter(router: router, builder: self)
        ))
    }
}

extension CoreRouter {
    func showCoachSettingsView() {
        router.showScreen(.push) { router in
            builder.coachSettingsView(router: router)
        }
    }
}

#Preview {
    let builder = CoreBuilder(interactor: CoreInteractor(container: DevPreview.shared.container()))
    RouterView { router in
        builder.coachSettingsView(router: router)
    }
}
