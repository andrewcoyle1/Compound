//
//  TakeBreakView.swift
//  Compound
//

import SwiftUI

/// The day someone is back, and what stops until then.
struct TakeBreakView: View {
    @State var presenter: TakeBreakPresenter

    var body: some View {
        PlanPage(title: "", subtitle: "") {
            StageTitle(title: String(localized: "Take a break"))
            StageMessage(String(localized: "Ill, hurt, away or just tired. You don’t have to say why."))
            VStack(alignment: .leading, spacing: 0) {
                Text("Back on").plateFont(.plateTitle).foregroundStyle(.inkSecondary)
                Text(verbatim: CircleWords.date(presenter.back))
                    .plateFont(.figureLarge)
                    .lineLimit(1)
                    .minimumScaleFactor(0.5)
                    .contentTransition(.numericText())
            }
            .accessibilityElement(children: .combine)
            .padding(.top, Spacing.m)
            SegmentPills(options: TakeBreakPresenter.lengths, selection: $presenter.days) { TakeBreakPresenter.lengthText($0) }
            DatePicker(selection: $presenter.back, in: presenter.range, displayedComponents: .date) {
                Text("Another Day").plateFont(.plateTitle)
            }
            .padding(.horizontal, Spacing.l)
            .frame(minHeight: PlateMetrics.actionWide)
            .plateSurface()
            ProgressNote(
                symbol: Symbol.friends, title: String(localized: "Your plates come off the bar"),
                detail: String(localized: "Friends see that you’re away, and until when.")
            )
            ProgressNote(
                symbol: Symbol.quiet, title: String(localized: "No nudges, and no training reminders"),
                detail: String(localized: "They start again the day you’re back.")
            )
            ProgressNote(
                symbol: Symbol.streak, title: String(localized: "Your streak waits"),
                detail: String(localized: "A week with a break in it never ends it."), method: .weeklySessionGoal
            )
        }
        .toolbar {
            ToolbarItem(placement: .cancellationAction) {
                Button(role: .close) { presenter.onClosePressed() }
            }
        }
        .footAction(String(localized: "Start My Break"), symbol: Symbol.away, isEnabled: !presenter.isSaving) { presenter.onStartPressed() }
        .onAppear { presenter.onViewAppear() }
    }
}

extension CoreBuilder {
    func takeBreakView(router: AnyRouter) -> some View {
        TakeBreakView(presenter: TakeBreakPresenter(interactor: interactor, router: CoreRouter(router: router, builder: self)))
    }
}

extension CoreRouter {
    func showTakeBreakView() {
        router.showScreen(.sheet) { router in builder.takeBreakView(router: router) }
    }
}

#Preview {
    let builder = CoreBuilder(interactor: CoreInteractor(container: DevPreview.shared.container()))
    RouterView { router in builder.takeBreakView(router: router) }
}
