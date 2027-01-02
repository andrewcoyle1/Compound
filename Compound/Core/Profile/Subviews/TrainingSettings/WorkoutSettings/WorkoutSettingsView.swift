import SwiftUI

struct WorkoutSettingsDelegate {
    var eventParameters: [String: Any]? {
        nil
    }
}

struct WorkoutSettingsView: View {
    
    @State var presenter: WorkoutSettingsPresenter
    let delegate: WorkoutSettingsDelegate
    
    var body: some View {
        PlanPage(title: String(localized: "Workout Settings"), subtitle: "") {
            ChoiceRow(title: String(localized: "Rest Timer"), detail: String(localized: "warm-ups, sides, between exercises"), symbol: Symbol.rest, isPicked: false) {
                presenter.onRestTimerSettingsPressed()
            }
            ChoiceRow(title: String(localized: "Smart Progression"), detail: String(localized: "one more rep, or more weight"), symbol: Symbol.smartProgression, isPicked: false) {
                presenter.onSmartProgressionSettingsPressed()
            }
            previousReference
            logging
            supersets
            display
        }
        .onAppear {
            presenter.onViewAppear(delegate: delegate)
        }
        .onDisappear {
            presenter.onViewDisappear(delegate: delegate)
        }
    }

    private var previousReference: some View {
        SettingSection(title: "Last Time Means", note: "Applies to the previous values shown beside each set while you train.") {
            ForEach(presenter.previousWorkoutReferenceOptions) { option in
                ChoiceRow(title: option.title, detail: option.subtitle, symbol: Symbol.history, isPicked: presenter.previousWorkoutReference == option) {
                    presenter.previousWorkoutReference = option
                }
            }
        }
    }

    private var logging: some View {
        SettingSection(title: "As You Log") {
            PlateGrid {
                SwitchPlate(title: String(localized: "Propagate Changes"), detail: String(localized: "an edit goes to the sets like it"), isOn: $presenter.propagateChanges)
                SwitchPlate(title: String(localized: "Effort (RPE)"), detail: String(localized: "how hard each set was"), isOn: $presenter.rirTracking)
                SwitchPlate(title: String(localized: "Exercise Auto-Next"), detail: String(localized: "move on when the rest ends"), isOn: $presenter.exerciseAutoNext)
                SwitchPlate(title: String(localized: "Add Smart Warm-Ups"), detail: String(localized: "by the weight and what’s already warm"), isOn: $presenter.addSmartWarmUps)
                SwitchPlate(title: String(localized: "Set Plan"), detail: String(localized: "drops, mini-sets and failure targets"), isOn: $presenter.setPlanning)
            }
        }
    }

    private var supersets: some View {
        SettingSection(title: "Supersets") {
            SwitchPlate(title: String(localized: "Superset Auto-Scroll"), detail: String(localized: "to the partner after each set"), isOn: $presenter.supersetAutoScroll)
            SettingPicks(
                title: String(localized: "Rest between superset partners"),
                options: presenter.supersetTransitionRestOptions, selection: $presenter.supersetTransitionRestSeconds,
                name: presenter.supersetTransitionRestTitle
            )
        }
    }

    private var display: some View {
        SettingSection(title: "On the Screen") {
            PlateGrid {
                SwitchPlate(title: String(localized: "Keep Screen On"), detail: String(localized: "while you train"), isOn: $presenter.keepAlive)
                SwitchPlate(title: String(localized: "Show on Lock Screen"), detail: String(localized: "and in the Dynamic Island"), isOn: $presenter.showOnLockScreen)
                SwitchPlate(title: String(localized: "Workout Timer"), detail: String(localized: "how long you've been going"), isOn: $presenter.showWorkoutTimer)
                SwitchPlate(title: String(localized: "Bodyweight Contribution"), detail: String(localized: "your own weight in the figures"), isOn: $presenter.showBodyweightContribution)
            }
        }
    }
}

#Preview {
    let container = DevPreview.shared.container()
    let interactor = CoreInteractor(container: container)
    let builder = CoreBuilder(interactor: interactor)
    let delegate = WorkoutSettingsDelegate()
    
    return RouterView { router in
        builder.workoutSettingsView(router: router, delegate: delegate)
    }
}

extension CoreBuilder {
    
    func workoutSettingsView(router: AnyRouter, delegate: WorkoutSettingsDelegate) -> some View {
        WorkoutSettingsView(
            presenter: WorkoutSettingsPresenter(
                interactor: interactor,
                router: CoreRouter(router: router, builder: self)
            ),
            delegate: delegate
        )
    }
    
}

extension CoreRouter {
    
    func showWorkoutSettingsView(delegate: WorkoutSettingsDelegate) {
        router.showScreen(.push) { router in
            builder.workoutSettingsView(router: router, delegate: delegate)
        }
    }
    
}
