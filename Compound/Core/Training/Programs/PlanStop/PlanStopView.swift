//
//  PlanStopView.swift
//  Compound
//

import SwiftUI

/// Something hurts, or it is enough: what the plan does now.
struct PlanStopView: View {
    @State var presenter: PlanStopPresenter

    var body: some View {
        PlanPage(title: presenter.mesocycle?.name ?? "", subtitle: String(localized: "round \(presenter.round) of \(presenter.rounds)")) {
            StageTitle(title: presenter.title)
            Text(verbatim: presenter.line).plateFont(.body).foregroundStyle(.inkSecondary)
            VStack(spacing: PlateMetrics.gap) {
                ForEach(presenter.choices, id: \.self) { choice in
                    ChoiceRow(
                        title: presenter.title(of: choice),
                        detail: presenter.detail(of: choice),
                        symbol: presenter.symbol(of: choice),
                        isPicked: presenter.choice == choice
                    ) { presenter.onChoicePressed(choice) }
                }
            }
            if presenter.reason == .hurt {
                ProgressNote(
                    symbol: Symbol.health,
                    title: String(localized: "If it's bad or doesn't go away"),
                    detail: String(localized: "See a doctor or a physio. We can't tell what it is.")
                )
            } else if presenter.choice == .noPlan {
                ProgressNote(
                    symbol: Symbol.undo,
                    title: String(localized: "You can come back"),
                    detail: String(localized: "\(presenter.mesocycle?.name ?? "") waits at round \(presenter.round), on the Training tab.")
                )
            }
        }
        .footCard(foldsBesideTab: true) {
            VStack(spacing: Spacing.s) {
                Button { Task { await presenter.onActionPressed() } } label: {
                    Label { Text(verbatim: presenter.actionTitle) } icon: { Image(systemName: presenter.symbol(of: presenter.choice)) }
                }
                .buttonStyle(.platePrimaryWide)
                .disabled(presenter.isSaving)
                if presenter.reason == .enough {
                    Button("Keep Going with \(presenter.mesocycle?.name ?? "")") { presenter.onKeepGoingPressed() }
                        .buttonStyle(.plateQuietWide)
                        .leftOutWhenFolded()
                }
            }
        }
        .reducedMotionAnimation(.plate, value: presenter.choice)
        .onAppear { presenter.onViewAppear() }
    }
}

struct UndoneBlockView: View {
    @State var presenter: UndoneBlockPresenter

    var body: some View {
        PlanPage(title: presenter.undone?.mesocycle.name ?? "", subtitle: String(localized: "open again")) {
            if let undone = presenter.undone {
                StageTitle(title: String(localized: "One left after all"))
                Text("You deleted \(presenter.workout).").plateFont(.body).foregroundStyle(.inkSecondary)
                ChoiceRow(
                    title: String(localized: "Do \(presenter.workout) again"),
                    detail: String(localized: "then the block is done"),
                    symbol: Symbol.repeatMacrocycle,
                    isPicked: !presenter.countsIt
                ) { presenter.onPicked(countsIt: false) }
                ChoiceRow(
                    title: String(localized: "Count it as done"),
                    detail: String(localized: "\(undone.block.done - 1) of \(undone.block.planned) is fine"),
                    symbol: Symbol.selected,
                    isPicked: presenter.countsIt
                ) { presenter.onPicked(countsIt: true) }
                if let since = undone.since, !presenter.countsIt {
                    ProgressNote(
                        symbol: Symbol.macrocycle,
                        title: String(localized: "\(since.name) waits"),
                        detail: undone.sinceDone == 0
                            ? String(localized: "It starts from its first round afterwards.")
                            : String(localized: "It starts from its first round afterwards. The \(undone.sinceDone) workouts you did of it stay.")
                    )
                }
            }
        }
        .footAction(presenter.actionTitle, symbol: Symbol.nextField, isEnabled: !presenter.isSaving) {
            Task { await presenter.onActionPressed() }
        }
    }
}

extension CoreBuilder {
    func planStopView(router: AnyRouter, delegate: PlanStopDelegate) -> some View {
        PlanStopView(presenter: PlanStopPresenter(
            interactor: interactor, router: CoreRouter(router: router, builder: self), delegate: delegate
        ))
    }

    func undoneBlockView(router: AnyRouter) -> some View {
        UndoneBlockView(presenter: UndoneBlockPresenter(interactor: interactor, router: CoreRouter(router: router, builder: self)))
    }
}

extension CoreRouter {
    func showPlanStopView(delegate: PlanStopDelegate) {
        router.showScreen(.push) { router in
            builder.planStopView(router: router, delegate: delegate)
        }
    }

    func showUndoneBlockView() {
        router.showScreen(.push) { router in
            builder.undoneBlockView(router: router)
        }
    }
}

#Preview("Something hurts") {
    let builder = CoreBuilder(interactor: CoreInteractor(container: DevPreview.shared.container()))
    RouterView { builder.planStopView(router: $0, delegate: PlanStopDelegate(reason: .hurt)) }
}

#Preview("Enough") {
    let builder = CoreBuilder(interactor: CoreInteractor(container: DevPreview.shared.container()))
    RouterView { builder.planStopView(router: $0, delegate: PlanStopDelegate(reason: .enough)) }
}
