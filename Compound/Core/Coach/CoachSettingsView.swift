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
    var hasConsented: Bool { interactor.coachHasConsented }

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

    /// The coach's screen asks for consent before anything else. No other screen offers the coach until then.
    func onConsentPressed() {
        router.showCoachChatView(delegate: CoachDelegate(showsCloseButton: false))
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
        ScrollView {
            VStack(alignment: .leading, spacing: Spacing.m) {
                PlateGrid {
                    if presenter.isPremium, !presenter.hasConsented {
                        ChoicePlate(
                            title: String(localized: "The coach can read your logs"), detail: String(localized: "only when you ask it something"),
                            symbol: Symbol.shown, isPicked: false
                        ) {
                            presenter.onConsentPressed()
                        }
                    } else if presenter.isPremium {
                        SwitchPlate(
                            title: String(localized: "AI Coach"), detail: String(localized: "on Today and other screens"),
                            isOn: Binding(get: { presenter.isOn }, set: { presenter.onIsOnChanged($0) })
                        )
                    } else {
                        ChoicePlate(title: String(localized: "AI Coach"), detail: String(localized: "Premium"), symbol: Symbol.coach, isPicked: false) {
                            presenter.onPremiumPressed()
                        }
                    }
                    // Here whether it is on or not: deleting the chats and withdrawing permission are behind it.
                    ChoicePlate(
                        title: String(localized: "Your Chats"), detail: String(localized: "and what the coach can read"),
                        symbol: Symbol.history, isPicked: false
                    ) {
                        presenter.onChatsPressed()
                    }
                }
                VStack(alignment: .leading, spacing: Spacing.xxs) {
                    Text("What it may read").plateFont(.title).accessibilityAddTraits(.isHeader)
                    Text("Only when you ask it something.").plateFont(.detail).foregroundStyle(.inkSecondary)
                }
                PlateGrid {
                    reads(String(localized: "Your training"), symbol: Symbol.workout)
                    reads(String(localized: "Your food"), symbol: Symbol.meal)
                    reads(String(localized: "Your weight and steps"), symbol: Symbol.scaleWeight)
                    reads(String(localized: "Photos, friends"), symbol: Symbol.hidden, isRead: false)
                }
                Text("Shows the coach on Today and Ask Coach on other screens. Turning it off keeps your chats.")
                    .plateFont(.note)
                    .foregroundStyle(.inkSecondary)
            }
            .padding()
        }
        .background(.canvas)
        .navigationTitle("Coach")
        .navigationBarTitleDisplayMode(.inline)
        .onAppear { presenter.onViewAppear() }
    }
}

private extension CoachSettingsView {
    func reads(_ title: String, symbol: String, isRead: Bool = true) -> some View {
        VStack(alignment: .leading, spacing: Spacing.xxs) {
            Image(systemName: symbol).plateFont(.plateTitle).accessibilityHidden(true)
            Spacer(minLength: Spacing.s)
            Text(isRead ? "Reads" : "Never").plateFont(.note).foregroundStyle(.inkSecondary)
            Text(verbatim: title).plateFont(.plateTitle)
        }
        .padding(PlateMetrics.padding)
        .frame(maxWidth: .infinity, minHeight: PlateMetrics.height, maxHeight: .infinity, alignment: .topLeading)
        .plateSurface()
        .accessibilityElement(children: .combine)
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
