//
//  VisitGymView.swift
//  Compound
//

import SwiftUI

struct VisitGymView: View {
    @State var presenter: VisitGymPresenter

    var body: some View {
        PlanPage(title: String(localized: "Somewhere New"), subtitle: String(localized: "first time here")) {
            StageTitle(title: String(localized: "What's here?"))
            Text("Tap what you see. Skip the rest.").plateFont(.body).foregroundStyle(.inkSecondary)
            TextField("Its name, if you like", text: $presenter.name)
                .plateFont(.title)
                .submitLabel(.done)
                .padding(PlateMetrics.padding)
                .plateSurface()
            PlateGrid {
                ForEach(VisitKit.allCases) { item in
                    ChoicePlate(title: item.name, isPicked: presenter.kit.contains(item)) { presenter.onKitPressed(item) }
                }
            }
            fits
            SwitchPlate(
                title: String(localized: "Forget this gym after"),
                detail: String(localized: "In a week. Your sets stay."),
                isOn: $presenter.isForgotten
            )
        }
        .footAction(String(localized: "Train Here"), symbol: Symbol.start, isEnabled: !presenter.isSaving) {
            Task { await presenter.onTrainPressed() }
        }
        .reducedMotionAnimation(.plate, value: presenter.kit)
        .onAppear { presenter.onViewAppear() }
    }

    private var fits: some View {
        let swaps = presenter.standIns.count
        let title = presenter.without == 0
            ? String(localized: "\(presenter.workoutName) works here")
            : String(localized: "\(presenter.without) exercises can't be done here")
        return ProgressNote(
            symbol: presenter.without == 0 ? Symbol.selected : Symbol.warning,
            title: title,
            detail: swaps == 0
                ? String(localized: "Nothing gets swapped.")
                : String(localized: "\(swaps) of \(presenter.exerciseCount) exercises get swapped."),
            isWarning: presenter.without > 0
        )
    }
}

extension CoreBuilder {
    func visitGymView(router: AnyRouter, delegate: VisitGymDelegate) -> some View {
        VisitGymView(presenter: VisitGymPresenter(
            interactor: interactor, router: CoreRouter(router: router, builder: self), delegate: delegate
        ))
    }
}

extension CoreRouter {
    func showVisitGymView(delegate: VisitGymDelegate) {
        router.showScreen(.push) { router in
            builder.visitGymView(router: router, delegate: delegate)
        }
    }
}

#Preview {
    let builder = CoreBuilder(interactor: CoreInteractor(container: DevPreview.shared.container()))
    RouterView { builder.visitGymView(router: $0, delegate: VisitGymDelegate(template: .mock, mesocycleId: nil)) }
}
