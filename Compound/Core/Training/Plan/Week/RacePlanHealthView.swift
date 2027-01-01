//
//  RacePlanHealthView.swift
//  Compound
//

import SwiftUI

struct RacePlanHealthView: View {
    @State var presenter: RacePlanHealthPresenter

    var body: some View {
        SheetFrame(detents: [.large]) {
            HStack(alignment: .top) {
                SheetTitle(title: String(localized: "How are you this week?"), detail: String(localized: "It only ever takes training away."))
                Spacer(minLength: Spacing.s)
                MethodInfoButton(.planHealth, color: .inkSecondary)
            }
            FlowLayout(spacing: Spacing.s) {
                ForEach(RacePlanHealthPresenter.Feeling.allCases, id: \.self) { feeling in
                    Button(feeling.title) { presenter.onFeelingPressed(feeling) }
                        .buttonStyle(PickStyle(isPicked: presenter.feeling == feeling))
                }
            }
            switch presenter.feeling {
            case .fine: EmptyView()
            case .sore: sore
            case .ill: ill
            case .back:
                PlanStepper(
                    title: String(localized: "Days without training"), value: $presenter.daysOff,
                    range: RacePlanHealthPresenter.daysOffRange, step: 1, unit: String(localized: "days without training")
                )
            }
        }
        .footAction(String(localized: "Change This Week"), symbol: Symbol.selected, isEnabled: presenter.canSave) {
            Task { await presenter.onSavePressed() }
        }
        .reducedMotionAnimation(.plate, value: presenter.feeling)
        .onAppear { presenter.onViewAppear() }
    }

    @ViewBuilder
    private var sore: some View {
        Text("Where?").plateFont(.plateTitle).foregroundStyle(.inkSecondary)
        FlowLayout(spacing: Spacing.s) {
            ForEach(SoreArea.allCases, id: \.self) { area in
                Button(area.title) { presenter.onAreaPressed(area) }.buttonStyle(PickStyle(isPicked: presenter.area == area))
            }
        }
        PlanStepper(
            title: String(localized: "Pain"), value: $presenter.pain, range: RacePlanHealthPresenter.painRange, step: 1,
            unit: String(localized: "of 10 at its worst")
        )
        Toggle("Worse the next morning", isOn: $presenter.isWorse)
            .plateFont(.plateTitle)
            .padding(Spacing.l)
            .plateSurface()
        Text("This isn’t a diagnosis. If you’re worried about it, see a physio or a doctor.").plateFont(.note).foregroundStyle(.inkSecondary)
    }

    @ViewBuilder
    private var ill: some View {
        ChoiceRow(
            title: String(localized: "A head cold"), detail: String(localized: "A runny nose, sneezing or a sore throat, and nothing else"),
            symbol: Symbol.goLower, isPicked: presenter.illness == .headCold
        ) { presenter.onIllnessPressed(.headCold) }
        ChoiceRow(
            title: String(localized: "Anything more"), detail: String(localized: "A fever, aches, or something in the chest or stomach"),
            symbol: Symbol.restDay, isPicked: presenter.illness == .feverOrChest
        ) { presenter.onIllnessPressed(.feverOrChest) }
        Text("This isn’t a diagnosis. If you’re worried about it, see a physio or a doctor.").plateFont(.note).foregroundStyle(.inkSecondary)
    }
}

private extension RacePlanHealthPresenter.Feeling {
    var title: String {
        switch self {
        case .fine: String(localized: "Fine")
        case .sore: String(localized: "Something’s sore")
        case .ill: String(localized: "plan.ill", defaultValue: "Ill")
        case .back: String(localized: "Back from a break")
        }
    }
}

#Preview {
    let builder = CoreBuilder(interactor: CoreInteractor(container: DevPreview.shared.container()))
    RouterView { builder.racePlanHealthView(router: $0, weekId: builder.interactor.racePlan?.weeks.first?.id ?? "") }
}
