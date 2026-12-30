import SwiftUI

struct RestTimerSettingsDelegate {
    var eventParameters: [String: Any]? {
        nil
    }
}

struct RestTimerSettingsView: View {

    @State var presenter: RestTimerSettingsPresenter
    let delegate: RestTimerSettingsDelegate

    var body: some View {
        PlanPage(title: String(localized: "Rest Timer"), subtitle: "") {
            SwitchPlate(title: String(localized: "Use Rest Timers"), detail: String(localized: "Rest timers will count down after each exercise set"), isOn: $presenter.useRestTimers)
            ChoiceRow(
                title: String(localized: "Timer Duration"), detail: String(localized: "how long, by the kind of lift"),
                symbol: Symbol.duration, isPicked: false
            ) {
                presenter.onTimerDurationPressed()
            }
            when
            scaling
            if presenter.plansSets {
                withinASet
                failureSets
            }
        }
        .onAppear {
            presenter.onViewAppear(delegate: delegate)
        }
        .onDisappear {
            presenter.onViewDisappear(delegate: delegate)
        }
    }

    private var when: some View {
        SettingSection(title: "When to Rest") {
            PlateGrid {
                SwitchPlate(title: String(localized: "Rest After Last Warm-Up Set"), detail: String(localized: "before the first working set"), isOn: $presenter.restAfterLastWarmUp)
                SwitchPlate(title: String(localized: "Rest Between Exercises"), detail: String(localized: "on the way to the next one"), isOn: $presenter.restBetweenExercises)
                SwitchPlate(title: String(localized: "Rest Between Left/Right Sets"), detail: String(localized: "before the other side"), isOn: $presenter.restBetweenSideSets)
            }
        }
    }

    private var scaling: some View {
        SettingSection(title: "Rest Scaling", note: "How much of the normal rest each of these gets.") {
            ForEach(RestTimerSettingsPresenter.ScalingType.allCases) { type in
                SettingPicks(
                    title: type.label, options: RestTimerSettingsPresenter.scalingOptions,
                    selection: Binding(get: { presenter.currentScaling(for: type) }, set: { presenter.updateScaling(for: type, value: $0) }),
                    name: presenter.formattedScaling
                )
            }
        }
    }

    // MARK: - Set Plan

    private var withinASet: some View {
        SettingSection(
            title: "Within a Set",
            note: "A set's normal rest follows its last piece. The Live Activity shows the short rest as a bar, not a countdown, and buzzes once."
        ) {
            ForEach(RestTimerSettingsPresenter.IntraSetKind.allCases) { kind in
                SettingPicks(
                    title: kind.title, detail: kind.subtitle, options: kind.options,
                    selection: Binding(get: { presenter.intraSetRest(for: kind) }, set: { presenter.onIntraSetRestSelected($0, for: kind) }),
                    name: presenter.secondsTitle
                )
            }
        }
    }

    private var failureSets: some View {
        SettingSection(title: "Failure Sets") {
            PlateGrid {
                SwitchPlate(title: String(localized: "Raise the Target"), detail: String(localized: "After beating it twice in a row"), isOn: $presenter.amrapRaisesTarget)
                SwitchPlate(title: String(localized: "Add Weight Instead"), detail: presenter.amrapAddsWeightSubtitle, isOn: $presenter.amrapAddsWeight)
                    // Without raising the target there is no ceiling to reach.
                    .disabled(!presenter.amrapRaisesTarget)
            }
            if presenter.amrapAddsWeight {
                Stepper(value: $presenter.amrapWeightCeiling, in: presenter.amrapCeilingRange) {
                    Text("Target \(presenter.amrapWeightCeiling)").plateFont(.plateTitle)
                }
                .padding(PlateMetrics.padding)
                .plateSurface()
                .disabled(!presenter.amrapRaisesTarget)
                .accessibilityLabel("Target that adds weight")
                .accessibilityValue("\(presenter.amrapWeightCeiling)")
            }
        }
    }
}

#Preview {
    let container = DevPreview.shared.container()
    let interactor = CoreInteractor(container: container)
    let builder = CoreBuilder(interactor: interactor)
    let delegate = RestTimerSettingsDelegate()

    return RouterView { router in
        builder.restTimerSettingsView(router: router, delegate: delegate)
    }
}

extension CoreBuilder {

    func restTimerSettingsView(router: AnyRouter, delegate: RestTimerSettingsDelegate) -> some View {
        RestTimerSettingsView(
            presenter: RestTimerSettingsPresenter(
                interactor: interactor,
                router: CoreRouter(router: router, builder: self)
            ),
            delegate: delegate
        )
    }

}

extension CoreRouter {

    func showRestTimerSettingsView(delegate: RestTimerSettingsDelegate) {
        router.showScreen(.push) { router in
            builder.restTimerSettingsView(router: router, delegate: delegate)
        }
    }

}
