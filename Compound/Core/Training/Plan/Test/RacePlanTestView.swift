//
//  RacePlanTestView.swift
//  Compound
//

import SwiftUI

struct RacePlanTestView: View {
    @State var presenter: RacePlanTestPresenter
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        PlanPage(title: "", subtitle: "") {
            SheetTitle(title: presenter.title, detail: presenter.subtitle)
            effort(0, value: $presenter.longer)
            if presenter.sport != .ride { effort(1, value: $presenter.shorter) }
            threshold
        }
        .scrollDismissesKeyboard(.interactively)
        .toolbar {
            ToolbarItem(placement: .cancellationAction) {
                Button(role: .close) { dismiss() }
            }
        }
        .footActions {
            PlateButtonPair {
                Button(presenter.useTitle, systemImage: Symbol.selected) { Task { await presenter.onUsePressed() } }
                    .buttonStyle(.platePrimaryWide)
                    .disabled(presenter.result == nil || presenter.isSaving)
                if !presenter.isSame {
                    Button(presenter.keepTitle) { Task { await presenter.onKeepPressed() } }
                        .buttonStyle(.plateQuietWide)
                        .disabled(presenter.isSaving)
                }
            }
        }
        .onAppear { presenter.onViewAppear() }
    }

    private func effort(_ index: Int, value: Binding<Int>) -> some View {
        PlanStepper(
            title: presenter.title, value: value, range: presenter.range, step: presenter.step, unit: presenter.unit(ofEffort: index)
        )
    }

    private var threshold: some View {
        VStack(alignment: .leading, spacing: Spacing.s) {
            HStack {
                Text("Your threshold").plateFont(.detailStrong).foregroundStyle(.inkSecondary)
                Spacer(minLength: Spacing.s)
                MethodInfoButton(.planThreshold, color: .inkSecondary)
            }
            AdaptiveStack(verticalAlignment: .firstTextBaseline, spacing: Spacing.s) {
                Figure(presenter.resultFigure, unit: presenter.unit, font: .figureHuge).contentTransition(.numericText())
                Spacer(minLength: 0)
                if let was = presenter.wasWords { Text(verbatim: was).plateFont(.detailStrong).foregroundStyle(.inkSecondary) }
            }
            Text(verbatim: presenter.result == nil ? String(localized: "The longer one has to go further than the shorter one.") : presenter.explanation)
                .plateFont(.detail)
                .foregroundStyle(.inkSecondary)
        }
        .padding(Spacing.l)
        .frame(maxWidth: .infinity, alignment: .leading)
        .plateSurface()
    }
}

#Preview("A ride") { TestPreview(sport: .ride) }
#Preview("A swim") { TestPreview(sport: .swim) }

private struct TestPreview: View {
    let sport: PlanSessionKind

    var body: some View {
        let builder = CoreBuilder(interactor: CoreInteractor(container: DevPreview.shared.container()))
        let week = builder.interactor.racePlan?.weeks.first
        let index = week?.week.sessions.firstIndex { $0.kind == sport } ?? 0
        RouterView { builder.racePlanTestView(router: $0, delegate: RacePlanSessionDelegate(weekId: week?.id ?? "", index: index)) }
    }
}
