//
//  PlanLengthView.swift
//  Compound
//

import SwiftUI

/// How many rounds a plan runs for, and which of them is easier.
struct PlanLengthView: View {
    @State var presenter: PlanLengthPresenter

    private var editor: PlanEditor { presenter.editor }

    var body: some View {
        PlanPage(title: String(localized: "How Long"), subtitle: editor.plan.name) {
            VStack(alignment: .leading, spacing: Spacing.xl) {
                rounds
                PlanRoundsStrip(editor: editor)
                VStack(alignment: .leading, spacing: Spacing.xxs) {
                    Text(verbatim: presenter.workoutsText).plateFont(.plateTitle)
                    if let limit = presenter.limitText {
                        Text(verbatim: limit).plateFont(.detail).foregroundStyle(.inkSecondary)
                    }
                }
                .accessibilityElement(children: .combine)
                easyRound
                SwitchPlate(
                    title: String(localized: "Phases"),
                    detail: String(localized: "Shows which phase each round is in: hypertrophy, strength, then power. Your targets stay as you set them."),
                    isOn: Binding(get: { editor.plan.periodisation }, set: { presenter.onPhasesChanged($0) })
                )
            }
        }
        .footAction(String(localized: "Done"), symbol: Symbol.selected) { presenter.onDonePressed() }
        .reducedMotionAnimation(.plate, value: editor.rounds)
        .onAppear { presenter.onViewAppear() }
    }

    private var rounds: some View {
        HStack(spacing: Spacing.s) {
            Figure(editor.rounds.formatted(), unit: String(localized: "rounds"), font: .hero)
                .frame(maxWidth: .infinity, alignment: .leading)
                .accessibilityIdentifier("PlanLength.rounds")
            Button("One round fewer", systemImage: Symbol.decrease) { presenter.onStepPressed(-1) }
                .disabled(!editor.canStepRounds(-1))
            Button("One round more", systemImage: Symbol.add) { presenter.onStepPressed(1) }
                .disabled(!editor.canStepRounds(1))
        }
        .buttonStyle(PlateRoundStyle(size: PlateMetrics.actionWide, isOnCanvas: true))
    }

    private var easyRound: some View {
        VStack(alignment: .leading, spacing: Spacing.s) {
            HStack(spacing: Spacing.xs) {
                Text("The easy round").plateFont(.title).accessibilityAddTraits(.isHeader)
                MethodInfoButton(.mesocycleDeload, color: .inkSecondary)
            }
            HStack(spacing: Spacing.s) {
                ForEach(presenter.easyRounds, id: \.self) { deload in
                    Button(deload.planTitle) { presenter.onEasyRoundPicked(deload) }
                        .buttonStyle(PickStyle(isPicked: editor.plan.deload == deload, isWide: true))
                        .accessibilityAddTraits(editor.plan.deload == deload ? .isSelected : [])
                }
            }
            .sensoryFeedback(.selection, trigger: editor.plan.deload)
        }
    }
}

extension CoreBuilder {
    func planLengthView(router: AnyRouter, delegate: PlanEditorDelegate) -> some View {
        PlanLengthView(presenter: PlanLengthPresenter(
            interactor: interactor,
            router: CoreRouter(router: router, builder: self),
            delegate: delegate
        ))
    }
}

extension CoreRouter {
    func showPlanLengthView(delegate: PlanEditorDelegate) {
        router.showScreen(.push) { router in
            builder.planLengthView(router: router, delegate: delegate)
        }
    }
}

#Preview {
    let builder = CoreBuilder(interactor: CoreInteractor(container: DevPreview.shared.container()))
    RouterView { router in
        builder.planLengthView(
            router: router,
            delegate: PlanEditorDelegate(editor: PlanEditor(interactor: builder.interactor, plan: .mock, isNew: false))
        )
    }
}
