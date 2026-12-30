//
//  TrainingOnlyView.swift
//  Compound
//
//  Food and weight, on or off. Off is for somebody who is only here to train.
//

import SwiftUI

@MainActor
protocol TrainingOnlyInteractor: GlobalInteractor {
    var isTrainingOnly: Bool { get }
    func setTrainingOnly(_ isOn: Bool) async
}

extension CoreInteractor: TrainingOnlyInteractor { }

@Observable
@MainActor
final class TrainingOnlyPresenter {
    private let interactor: TrainingOnlyInteractor
    private(set) var isFoodOn: Bool

    init(interactor: TrainingOnlyInteractor) {
        self.interactor = interactor
        isFoodOn = !interactor.isTrainingOnly
    }

    var title: String { isFoodOn ? String(localized: "Food is on") : String(localized: "Food is off") }

    var detail: String {
        isFoodOn
            ? String(localized: "Today asks what you ate and what you weigh.")
            : String(localized: "No calories, no weight, no reminders. Turn it on any day.")
    }

    func onViewAppear() {
        interactor.trackEvent(eventName: "TrainingOnlyView_Appear", parameters: nil, type: .analytic)
    }

    func onFoodChanged(_ isOn: Bool) {
        guard isOn != isFoodOn else { return }
        isFoodOn = isOn
        interactor.playHaptic(option: .selection)
        interactor.trackEvent(eventName: "TrainingOnlyView_Change", parameters: ["food_on": isOn], type: .analytic)
        Task { await interactor.setTrainingOnly(!isOn) }
    }
}

struct TrainingOnlyView: View {
    @State var presenter: TrainingOnlyPresenter

    var body: some View {
        PlanPage(title: String(localized: "Food and weight"), subtitle: "") {
            VStack(alignment: .leading, spacing: Spacing.xs) {
                Text(verbatim: presenter.title).plateFont(.figure).accessibilityAddTraits(.isHeader)
                StageMessage(presenter.detail)
            }
            SwitchPlate(
                title: String(localized: "Food and weight"),
                detail: String(localized: "on Today, and in what you're reminded of"),
                isOn: Binding(get: { presenter.isFoodOn }, set: { presenter.onFoodChanged($0) })
            )
            ProgressNote(
                symbol: Symbol.locked,
                title: String(localized: "What you logged stays"),
                detail: String(localized: "The Nutrition tab still opens, and this choice is kept on this phone.")
            )
        }
        .onAppear { presenter.onViewAppear() }
    }
}

extension CoreBuilder {
    func trainingOnlyView() -> some View {
        TrainingOnlyView(presenter: TrainingOnlyPresenter(interactor: interactor))
    }
}

extension CoreRouter {
    func showTrainingOnlyView() {
        router.showScreen(.push) { _ in
            builder.trainingOnlyView()
        }
    }
}

#Preview {
    let builder = CoreBuilder(interactor: CoreInteractor(container: DevPreview.shared.container()))
    return NavigationStack { builder.trainingOnlyView() }
}
