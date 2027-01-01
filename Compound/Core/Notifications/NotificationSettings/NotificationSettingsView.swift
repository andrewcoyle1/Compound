//
//  NotificationSettingsView.swift
//  Compound
//
//  Created by Andrew Coyle on 29/09/2026.
//

import SwiftUI

struct NotificationSettingsDelegate {

}

struct NotificationSettingsView: View {

    let delegate: NotificationSettingsDelegate
    @State var presenter: NotificationSettingsPresenter
    @Environment(\.scenePhase) private var scenePhase

    @State private var isPickingHour = false

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: Spacing.xl) {
                if let prompt = presenter.permissionPrompt { permission(prompt) }
                Group {
                    reminders
                    friends
                }
                .disabled(!presenter.canChangeSwitches)
            }
            .padding()
        }
        .background(.canvas)
        .modifier(NotificationSettingsFoot(presenter: presenter) { isPickingHour = true })
        .sheet(isPresented: $isPickingHour) {
            ReminderHourSheet(hour: presenter.streakReminderHour) { presenter.streakReminderHour = $0 }
        }
        .navigationTitle("Notification Settings")
        .navigationBarTitleDisplayMode(.inline)
        .onAppear { presenter.onViewAppear() }
        .onDisappear { presenter.onViewDisappear() }
        .task { await presenter.checkPermissions() }
        .onChange(of: scenePhase) { _, phase in
            if phase == .active { presenter.onSceneBecameActive() }
        }
    }

    private func permission(_ prompt: NotificationSettingsPresenter.PermissionPrompt) -> some View {
        VStack(alignment: .leading, spacing: Spacing.xs) {
            Text("Notifications are off").plateFont(.title)
            Text(prompt == .askFirst
                ? "Turn them on to get what you pick below."
                : "Notifications for Compound are turned off in Settings. Allow them there to use these switches.")
                .plateFont(.detail)
                .foregroundStyle(.inkSecondary)
        }
        .padding(Spacing.l)
        .frame(maxWidth: .infinity, alignment: .leading)
        .plateSurface()
        .accessibilityElement(children: .combine)
    }

    private var reminders: some View {
        VStack(alignment: .leading, spacing: Spacing.s) {
            title("Reminders")
            PlateGrid {
                SwitchPlate(title: String(localized: "Workouts"), detail: presenter.trainingRemindersDetail, isOn: $presenter.isTrainingRemindersEnabled)
                    .settles(0)
                SwitchPlate(
                    title: String(localized: "Streak"), detail: String(localized: "only on a day this week's goal needs"),
                    isOn: $presenter.isStreakReminderEnabled
                )
                .settles(1)
                SwitchPlate(title: String(localized: "Meals"), detail: String(localized: "at breakfast, lunch and dinner"), isOn: $presenter.isMealRemindersEnabled)
                    .settles(2)
                SwitchPlate(title: String(localized: "Weigh In"), detail: presenter.weighInReminderDetail, isOn: $presenter.isWeighInReminderEnabled)
                    .settles(3)
                if let date = presenter.foodReminderAt {
                    SwitchPlate(
                        title: String(localized: "What you ate"),
                        detail: date.formatted(.dateTime.weekday(.wide).hour().minute()),
                        isOn: Binding(get: { true }, set: { if !$0 { presenter.onFoodReminderTurnedOff() } })
                    )
                    .settles(4)
                }
                SwitchPlate(title: String(localized: "Weekly digest"), detail: String(localized: "Sunday evening"), isOn: $presenter.isWeeklyDigestEnabled)
                    .settles(5)
            }
        }
    }

    private var friends: some View {
        VStack(alignment: .leading, spacing: Spacing.s) {
            title("From Friends")
            FlowLayout(spacing: Spacing.s) {
                pill("Likes", isOn: $presenter.isLikesPushEnabled)
                pill("Comments", isOn: $presenter.isCommentsPushEnabled)
                pill("Mentions", isOn: $presenter.isMentionsPushEnabled)
                pill("New followers", isOn: $presenter.isFollowsPushEnabled)
                pill("Nudges", isOn: $presenter.isNudgesPushEnabled)
                pill("Shares", isOn: $presenter.isSharesPushEnabled)
                pill("Challenges", isOn: $presenter.isChallengesPushEnabled)
            }
        }
    }

    private func title(_ title: LocalizedStringKey) -> some View {
        Text(title)
            .plateFont(.title)
            .accessibilityAddTraits(.isHeader)
    }

    /// Black with a check when it is on, so the color is never the only sign.
    private func pill(_ title: LocalizedStringKey, isOn: Binding<Bool>) -> some View {
        Button { isOn.wrappedValue.toggle() } label: {
            HStack(spacing: Spacing.xs) {
                if isOn.wrappedValue { Image(systemName: Symbol.selected) }
                Text(title)
            }
        }
        .buttonStyle(PickStyle(isPicked: isOn.wrappedValue))
        .sensoryFeedback(.selection, trigger: isOn.wrappedValue)
        .accessibilityAddTraits(.isToggle)
    }
}

/// When the streak reminder comes, or, with notifications off, the way to turn them on.
private struct NotificationSettingsFoot: ViewModifier {
    let presenter: NotificationSettingsPresenter
    let onChangeTime: () -> Void

    func body(content: Content) -> some View {
        switch presenter.permissionPrompt {
        case .askFirst:
            content.footAction(String(localized: "Turn On Notifications"), symbol: Symbol.notifications, action: presenter.onRequestNotificationsPressed)
        case .denied:
            content.footAction(String(localized: "Open Settings"), symbol: Symbol.settings, action: presenter.onOpenSettingsPressed)
        case nil:
            if presenter.isStreakReminderEnabled {
                content.footCard(foldsBesideTab: true) {
                    FootFigure(figure: ReminderHour.text(presenter.streakReminderHour), detail: String(localized: "streak reminder"), standsAlone: true) {
                        Button("Change Time", systemImage: Symbol.duration, action: onChangeTime)
                            .buttonStyle(.platePrimary)
                    }
                }
            } else {
                content
            }
        }
    }
}

private enum ReminderHour {
    /// "6:00 PM", or "18:00" where the phone tells time that way.
    static func text(_ hour: Int) -> String {
        let date = Calendar.current.date(bySettingHour: hour, minute: 0, second: 0, of: .now) ?? .now
        return date.formatted(date: .omitted, time: .shortened)
    }
}

struct ReminderHourSheet: View {
    @State var hour: Int
    let onDone: (Int) -> Void

    @Environment(\.dismiss) private var dismiss

    var body: some View {
        SheetFrame(detents: [.medium]) {
            Text("Remind me at")
                .plateFont(.title)
                .accessibilityAddTraits(.isHeader)
            Picker("Remind me at", selection: $hour) {
                ForEach(0..<24, id: \.self) { hour in
                    Text(verbatim: ReminderHour.text(hour)).tag(hour)
                }
            }
            .pickerStyle(.wheel)
            .labelsHidden()
            Button("Done", systemImage: Symbol.selected) {
                onDone(hour)
                dismiss()
            }
            .buttonStyle(.platePrimaryWide)
        }
    }
}

extension CoreBuilder {

    func notificationSettingsView(delegate: NotificationSettingsDelegate, router: AnyRouter) -> some View {
        NotificationSettingsView(
            delegate: delegate,
            presenter: NotificationSettingsPresenter(
                interactor: interactor,
                router: CoreRouter(
                    router: router,
                    builder: self
                )
            )
        )
    }
}

extension CoreRouter {

    func showNotificationSettingsView(delegate: NotificationSettingsDelegate) {
        router.showScreen(.push) { router in
            builder.notificationSettingsView(delegate: delegate, router: router)
        }
    }
}

#Preview {
    let container = DevPreview.shared.container()
    let interactor = CoreInteractor(container: container)
    let builder = CoreBuilder(interactor: interactor)
    let delegate = NotificationSettingsDelegate()
    RouterView { router in
        builder.notificationSettingsView(delegate: delegate, router: router)
    }
}
