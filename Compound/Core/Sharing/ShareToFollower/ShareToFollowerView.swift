//
//  ShareToFollowerView.swift
//  Compound
//

import SwiftUI

struct ShareToFollowerDelegate {
    let payload: ShareModel.Payload
    /// Already picked, when it is opened from someone's page.
    var recipientId: String?
}

struct ShareToFollowerView: View {

    @State var presenter: ShareToFollowerPresenter

    var body: some View {
        PlanPage(title: String(localized: "Send \(presenter.delegate.payload.name)"), subtitle: "") {
            content
            if presenter.recipients.isEmpty {
                ProgressNote(
                    symbol: Symbol.friends,
                    title: String(localized: "No one to share with"),
                    detail: String(localized: "You can share with people you follow who follow you back.")
                )
            } else {
                Text("To").plateFont(.plateTitle).accessibilityAddTraits(.isHeader)
                PersonPicker(users: presenter.recipients, isPicked: presenter.isSelected, onPick: presenter.onRecipientPressed)
                ProgressNote(
                    symbol: Symbol.copy,
                    title: String(localized: "They get a copy"),
                    detail: String(localized: "Changing yours later never changes theirs.")
                )
            }
        }
        .toolbar {
            ToolbarItem(placement: .cancellationAction) {
                Button(role: .close) { presenter.onCancelPressed() }
            }
        }
        .footAction(
            presenter.canSend ? String(localized: "Send to \(presenter.recipientNames)") : String(localized: "Send"),
            symbol: Symbol.sendPlan,
            isEnabled: presenter.canSend
        ) { presenter.onSendPressed() }
        .onAppear { presenter.onViewAppear() }
        .onDisappear { presenter.onViewDisappear() }
    }

    /// What is being sent: a workout by its exercises, a plan by its workouts.
    private var content: some View {
        switch presenter.delegate.payload {
        case .template(let template):
            let sets = template.exercises.reduce(0) { $0 + $1.setTargets.count }
            return ArtPlate(
                title: template.name,
                figure: template.exercises.count.formatted(),
                unit: String(localized: "exercises"),
                detail: sets > 0 ? Format.sets(Double(sets)) : nil,
                imageName: template.picture.imageName,
                focus: template.picture.focus
            )
        case .mesocycle(let plan):
            let workouts = plan.workoutTemplates.filter { !$0.exercises.isEmpty }
            let picture = ExercisePicture.first(of: workouts.flatMap(\.exercises).map(\.exercise))
            return ArtPlate(
                title: plan.name,
                figure: workouts.count.formatted(),
                unit: String(localized: "workouts a round"),
                detail: String(localized: "\(plan.numMicrocycles) rounds"),
                imageName: picture.imageName,
                focus: picture.focus
            )
        }
    }
}

extension CoreBuilder {
    func shareToFollowerView(router: AnyRouter, delegate: ShareToFollowerDelegate) -> some View {
        ShareToFollowerView(
            presenter: ShareToFollowerPresenter(
                interactor: interactor,
                router: CoreRouter(router: router, builder: self),
                delegate: delegate
            )
        )
    }
}

extension CoreRouter {
    func showShareToFollowerView(delegate: ShareToFollowerDelegate) {
        router.showScreen(.sheet) { router in
            builder.shareToFollowerView(router: router, delegate: delegate)
        }
    }
}

#Preview {
    let container = DevPreview.shared.container()
    let interactor = CoreInteractor(container: container)
    let builder = CoreBuilder(interactor: interactor)
    RouterView { router in
        builder.shareToFollowerView(router: router, delegate: ShareToFollowerDelegate(payload: .template(.mock)))
    }
}
