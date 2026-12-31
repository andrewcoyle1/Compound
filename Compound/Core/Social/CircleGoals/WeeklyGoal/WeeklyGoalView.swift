import SwiftUI

/// A one-tap sheet for the weekly session goal, opened from the user's own profile and from the
/// Dashboard strip while no goal is set.
struct WeeklyGoalView: View {

    @State var presenter: WeeklyGoalPresenter

    var body: some View {
        SheetFrame {
            SheetTitle(
                title: presenter.selectedGoal == nil ? String(localized: "Set your weekly session goal") : String(localized: "Weekly Goal"),
                detail: String(localized: "Your circle sees your progress towards this as a ring round your face.")
            )
            SettingPicks(
                title: String(localized: "Sessions a week"),
                options: CircleWeek.goalRange.map(Optional.some),
                selection: goalSelection,
                name: { ($0 ?? 0).formatted() }
            )
            .disabled(presenter.isSaving)
            HStack {
                Text("Where this comes from").plateFont(.note).foregroundStyle(.inkSecondary)
                Spacer(minLength: Spacing.s)
                MethodInfoButton(.weeklySessionGoal)
            }
        }
        .toolbar {
            ToolbarItem(placement: .cancellationAction) {
                Button(role: .close) { presenter.onCancelPressed() }
            }
        }
        .onAppear { presenter.onViewAppear() }
        .onDisappear { presenter.onViewDisappear() }
    }

    private var goalSelection: Binding<Int?> {
        Binding(
            get: { presenter.selectedGoal },
            set: { goal in
                if let goal { presenter.onGoalSelected(goal) }
            }
        )
    }
}

#Preview {
    let container = DevPreview.shared.container()
    let builder = CoreBuilder(interactor: CoreInteractor(container: container))
    return RouterView { router in
        builder.weeklyGoalView(router: router)
    }
}

extension CoreBuilder {

    func weeklyGoalView(router: AnyRouter) -> some View {
        WeeklyGoalView(
            presenter: WeeklyGoalPresenter(
                interactor: interactor,
                router: CoreRouter(router: router, builder: self)
            )
        )
    }

}

extension CoreRouter {

    func showWeeklyGoalView() {
        router.showScreen(.sheetConfig(config: .half)) { router in
            builder.weeklyGoalView(router: router)
        }
    }

}
