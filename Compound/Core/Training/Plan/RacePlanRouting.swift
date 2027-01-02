//
//  RacePlanRouting.swift
//  Compound
//
//  The ways between the training plan's screens, and into them from Today and Training.
//

import SwiftUI

/// The ways in, for a screen outside the plan.
@MainActor
protocol RacePlanEntryRouter: GlobalRouter {
    func showRacePlanView()
    func showMakeRacePlanView()
    func showRacePlanWeekView(weekId: String)
    func showRacePlanSessionView(delegate: RacePlanSessionDelegate)
    func showRacePlanMoveView(delegate: RacePlanSessionDelegate)
    func showRacePlanProposalView()
}

@MainActor
protocol RacePlanRouter: RacePlanEntryRouter, ShareSheetRouter {
    func showRacePlanTestView(delegate: RacePlanSessionDelegate)
    func showRacePlanHealthView(weekId: String)
    func showRacePlanShareView(weekId: String)
}

/// One planned session: its week, and its place among that week's sessions.
struct RacePlanSessionDelegate: Equatable {
    let weekId: String
    let index: Int
}

extension RacePlanRouter {

    /// Saves, and says so when it didn't. Nothing here waits for the server.
    func saving(_ name: String, for interactor: RacePlanInteractor, _ work: () async throws -> Void) async -> Bool {
        do {
            try await work()
            interactor.trackEvent(eventName: "RacePlan_\(name)_Success", parameters: nil, type: .analytic)
            interactor.playHaptic(option: .success)
            return true
        } catch {
            interactor.trackEvent(eventName: "RacePlan_\(name)_Fail", parameters: error.eventParameters, type: .severe)
            showAlert(title: String(localized: "Unable to Save Your Plan"), error: error)
            return false
        }
    }
}

extension CoreRouter: RacePlanRouter {

    func showRacePlanView() {
        router.showScreen(.push) { router in builder.racePlanView(router: router) }
    }

    func showMakeRacePlanView() {
        router.showScreen(.sheetConfig(config: .full)) { router in builder.makeRacePlanView(router: router) }
    }

    func showRacePlanWeekView(weekId: String) {
        router.showScreen(.push) { router in builder.racePlanWeekView(router: router, weekId: weekId) }
    }

    func showRacePlanSessionView(delegate: RacePlanSessionDelegate) {
        router.showScreen(.push) { router in builder.racePlanSessionView(router: router, delegate: delegate) }
    }

    func showRacePlanMoveView(delegate: RacePlanSessionDelegate) {
        router.showScreen(.sheet) { router in builder.racePlanMoveView(router: router, delegate: delegate) }
    }

    func showRacePlanTestView(delegate: RacePlanSessionDelegate) {
        router.showScreen(.sheetConfig(config: .full)) { router in builder.racePlanTestView(router: router, delegate: delegate) }
    }

    func showRacePlanHealthView(weekId: String) {
        router.showScreen(.sheet) { router in builder.racePlanHealthView(router: router, weekId: weekId) }
    }

    func showRacePlanShareView(weekId: String) {
        router.showScreen(.sheetConfig(config: .full)) { router in builder.racePlanShareView(router: router, weekId: weekId) }
    }

    func showRacePlanProposalView() {
        router.showScreen(.sheetConfig(config: .full)) { router in builder.racePlanProposalView(router: router) }
    }
}

extension CoreBuilder {

    private func racePlanRouter(_ router: AnyRouter) -> CoreRouter { CoreRouter(router: router, builder: self) }

    func racePlanView(router: AnyRouter) -> some View {
        afterHealthNotice(router: router) {
            RacePlanView(presenter: RacePlanPresenter(interactor: interactor, router: racePlanRouter(router)))
        }
    }

    func makeRacePlanView(router: AnyRouter) -> some View {
        afterHealthNotice(router: router) {
            MakeRacePlanView(presenter: MakeRacePlanPresenter(interactor: interactor, router: racePlanRouter(router)))
        }
    }

    func racePlanWeekView(router: AnyRouter, weekId: String) -> some View {
        RacePlanWeekView(presenter: RacePlanWeekPresenter(interactor: interactor, router: racePlanRouter(router), weekId: weekId))
    }

    func racePlanSessionView(router: AnyRouter, delegate: RacePlanSessionDelegate) -> some View {
        afterHealthNotice(router: router) {
            RacePlanSessionView(presenter: RacePlanSessionPresenter(interactor: interactor, router: racePlanRouter(router), delegate: delegate))
        }
    }

    func racePlanMoveView(router: AnyRouter, delegate: RacePlanSessionDelegate) -> some View {
        RacePlanMoveView(presenter: RacePlanMovePresenter(interactor: interactor, router: racePlanRouter(router), delegate: delegate))
    }

    func racePlanTestView(router: AnyRouter, delegate: RacePlanSessionDelegate) -> some View {
        RacePlanTestView(presenter: RacePlanTestPresenter(interactor: interactor, router: racePlanRouter(router), delegate: delegate))
    }

    func racePlanHealthView(router: AnyRouter, weekId: String) -> some View {
        RacePlanHealthView(presenter: RacePlanHealthPresenter(interactor: interactor, router: racePlanRouter(router), weekId: weekId))
    }

    func racePlanShareView(router: AnyRouter, weekId: String) -> some View {
        RacePlanShareView(presenter: RacePlanSharePresenter(interactor: interactor, router: racePlanRouter(router), weekId: weekId))
    }

    func racePlanProposalView(router: AnyRouter) -> some View {
        RacePlanProposalView(presenter: RacePlanProposalPresenter(interactor: interactor, router: racePlanRouter(router)))
    }
}
