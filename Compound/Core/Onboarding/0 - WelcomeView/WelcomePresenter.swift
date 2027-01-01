//
//  WelcomePresenter.swift
//  Compound
//
//  Created by Andrew Coyle on 28/10/2025.
//

import Foundation

/// The first screen: what to do first, and straight in. The app signs in without a name behind it, so an
/// account comes later, once there is something to lose.
@Observable
@MainActor
class WelcomePresenter {
    private let interactor: WelcomeInteractor
    private let router: WelcomeRouter

    private(set) var picked: FirstLog = .workout
    /// Pressed before the app had signed in, which the very first start needs a signal for.
    private(set) var isWaiting = false
    private var hasLeft = false

    init(
        interactor: WelcomeInteractor,
        router: WelcomeRouter
    ) {
        self.interactor = interactor
        self.router = router
    }

    var userId: String? { interactor.currentUser?.userId }

    var isOffline: Bool { interactor.isOffline }

    /// Nobody is signed in yet, and there is a reason to say so: no network, or a start that is being waited for.
    var needsSignal: Bool { userId == nil && (isOffline || isWaiting) }

    /// Somebody already signed in isn't asked whether they have an account.
    var canSignIn: Bool { interactor.currentUser?.isAnonymous != false }

    func onViewAppear(delegate: WelcomeDelegate) {
        hasLeft = false
        interactor.trackScreenEvent(event: Event.onAppear(delegate: delegate))
    }

    func onViewDisappear(delegate: WelcomeDelegate) {
        interactor.trackEvent(event: Event.onDisappear(delegate: delegate))
    }

    func onPicked(_ log: FirstLog) {
        picked = log
    }

    func onStartPressed() {
        interactor.trackEvent(event: Event.start(log: picked))
        guard interactor.currentUser != nil else {
            isWaiting = true
            return
        }
        start()
    }

    /// The profile landed after the screen did. Someone with an account has nothing to pick: straight in.
    func onUserArrived() {
        guard let user = interactor.currentUser else { return }
        if isWaiting {
            start()
        } else if user.isAnonymous == false {
            enter()
        }
    }

    private func start() {
        interactor.setFirstLog(picked)
        enter()
    }

    private func enter() {
        guard !hasLeft else { return }
        hasLeft = true
        isWaiting = false
        if interactor.isPremium {
            router.switchToCoreModule()
        } else {
            router.showSubscriptionView()
        }
    }

    func onSignInPressed() {
        interactor.trackEvent(event: Event.signIn)
        router.showAuthView(delegate: AuthDelegate(isWelcome: true))
    }
}

extension WelcomePresenter {

    enum Event: LoggableEvent {
        case onAppear(delegate: WelcomeDelegate)
        case onDisappear(delegate: WelcomeDelegate)
        case start(log: FirstLog)
        case signIn

        var eventName: String {
            switch self {
            case .onAppear:     return "WelcomeView_Appear"
            case .onDisappear:  return "WelcomeView_Disappear"
            case .start:        return "WelcomeView_Start_Pressed"
            case .signIn:       return "WelcomeView_SignIn_Pressed"
            }
        }

        var parameters: [String: Any]? {
            switch self {
            case .onAppear(delegate: let delegate), .onDisappear(delegate: let delegate):
                return delegate.eventParameters
            case .start(log: let log):
                return ["first_log": log.rawValue]
            case .signIn:
                return nil
            }
        }

        var type: LogType { .analytic }
    }
}
