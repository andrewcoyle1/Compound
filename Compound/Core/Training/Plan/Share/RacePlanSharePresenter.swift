//
//  RacePlanSharePresenter.swift
//  Compound
//

import SwiftUI

@MainActor
protocol RacePlanShareInteractor: RacePlanInteractor {
    var workoutSessions: [WorkoutSessionModel] { get }
}

extension RacePlanShareInteractor {
    /// Nil once the week isn't in the plan any more.
    func shareContent(ofWeek weekId: String) -> RacePlanShareContent? {
        racePlan.flatMap { plan in
            RacePlanShareContent(
                weekId: weekId, of: plan, cardio: cardioSessions, workouts: workoutSessions.filter { $0.authorId == userId },
                wording: PlanWording(user: currentUser)
            )
        }
    }
}

extension CoreInteractor: RacePlanShareInteractor { }

/// One week of the plan as a picture, in the card someone swipes to.
@Observable
@MainActor
final class RacePlanSharePresenter {

    private let interactor: RacePlanShareInteractor
    private let router: RacePlanRouter
    private let weekId: String
    var card: RacePlanShareCard

    init(interactor: RacePlanShareInteractor, router: RacePlanRouter, weekId: String, card: RacePlanShareCard = .bar) {
        self.interactor = interactor
        self.router = router
        self.weekId = weekId
        self.card = card
    }

    /// Nil when there is nothing to share.
    var content: RacePlanShareContent? {
        interactor.shareContent(ofWeek: weekId).flatMap { $0.cards.isEmpty ? nil : $0 }
    }

    func onViewAppear() {
        interactor.trackScreenEvent(event: AnyLoggableEvent(eventName: "RacePlanShareView_Appear"))
    }

    /// Shares the card on screen, in the appearance it is seen in.
    func onSharePressed(in colorScheme: ColorScheme) {
        guard let content else { return }
        let card = content.cards.contains(card) ? card : .bar
        guard let image = RacePlanShareCardView.render(content, as: card, in: colorScheme) else {
            interactor.trackEvent(eventName: "RacePlanShare_Render_Fail", parameters: nil, type: .severe)
            router.showSimpleAlert(title: String(localized: "Unable to create the image"), subtitle: String(localized: "Please try again."))
            return
        }
        interactor.trackEvent(eventName: "RacePlanShare_Share_\(card.rawValue.capitalized)", parameters: nil, type: .analytic)
        router.showShareSheet(items: [image])
    }
}
