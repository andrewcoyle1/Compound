//
//  HabitHelpView.swift
//  Compound
//

import SwiftUI

/// When to be asked, the day that gets away, or a weigh-in that wasn't written down.
struct HabitHelpView: View {
    @State var presenter: HabitHelpPresenter

    var body: some View {
        Group {
            switch presenter.page {
            case .reminder: reminder
            case .lateDay(let day): late(day)
            case .missedWeighIn: missed
            }
        }
        .onAppear { presenter.onViewAppear() }
    }

    // MARK: - When to weigh in

    private var reminder: some View {
        PlanPage(title: String(localized: "Weigh-Ins"), subtitle: String(localized: "a reminder")) {
            StageTitle(title: String(localized: "When do you wake up?"))
            Text("We ask only if you haven't yet.").plateFont(.body).foregroundStyle(.inkSecondary)
            DatePicker("Time", selection: $presenter.time, displayedComponents: .hourAndMinute)
                .datePickerStyle(.wheel)
                .labelsHidden()
                .frame(maxWidth: .infinity)
                .padding(.horizontal, Spacing.l)
                .plateSurface()
            if let usual = presenter.usualMinutes, usual == presenter.reminder.minutes {
                ProgressNote(
                    symbol: Symbol.duration,
                    title: String(localized: "That's when you usually weigh in"),
                    detail: String(localized: "The middle of your last mornings.")
                )
            }
            PlateGrid {
                SwitchPlate(
                    title: String(localized: "Stop at enough"),
                    detail: String(localized: "No more that week once you reach the line"),
                    isOn: $presenter.reminder.stopsAtEnough
                )
                SwitchPlate(
                    title: String(localized: "Not at weekends"),
                    detail: String(localized: "Saturday and Sunday stay quiet"),
                    isOn: $presenter.reminder.skipsWeekends
                )
            }
        }
        .footCard(foldsBesideTab: true) {
            VStack(spacing: Spacing.s) {
                Button("Remind Me", systemImage: Symbol.notifications) { Task { await presenter.onRemindPressed() } }
                    .buttonStyle(.platePrimaryWide)
                if presenter.isReminderOn {
                    Button("Stop Reminding Me") { Task { await presenter.onStopRemindingPressed() } }
                        .buttonStyle(.plateQuietWide)
                        .leftOutWhenFolded()
                }
            }
            .disabled(presenter.isSaving)
        }
    }

    // MARK: - The day that gets away

    private func late(_ day: HabitLog.LateDay) -> some View {
        PlanPage(title: String(localized: "Food"), subtitle: String(localized: "the last \(day.weeks) weeks")) {
            StageTitle(title: String(localized: "\(presenter.lateName) gets away"))
            Text("You logged \(day.kept) of the last \(day.weeks).").plateFont(.body).foregroundStyle(.inkSecondary)
            ForEach(presenter.lateChoices, id: \.self) { choice in
                ChoiceRow(
                    title: title(of: choice), detail: detail(of: choice), symbol: symbol(of: choice), isPicked: presenter.choice == choice
                ) { presenter.onLateChoicePressed(choice) }
            }
        }
        .footAction(lateAction, symbol: symbol(of: presenter.choice), isEnabled: !presenter.isSaving) {
            Task { await presenter.onLateActionPressed() }
        }
    }

    private func title(of choice: HabitHelpPresenter.LateChoice) -> String {
        switch choice {
        case .copy: return String(localized: "Copy an earlier \(presenter.lateName)")
        case .ask: return String(localized: "Ask me on \(presenter.lateName) evening")
        case .off: return String(localized: "\(presenter.lateName) is off")
        }
    }

    private func detail(of choice: HabitHelpPresenter.LateChoice) -> String {
        switch choice {
        case .copy:
            let onto = presenter.copy?.onto.formatted(.dateTime.month(.abbreviated).day()) ?? ""
            return String(localized: "onto \(onto), then fix what changed")
        case .ask: return String(localized: "once, at \(presenter.askDate?.formatted(date: .omitted, time: .shortened) ?? "")")
        case .off: return String(localized: "the other six are enough")
        }
    }

    private func symbol(of choice: HabitHelpPresenter.LateChoice) -> String {
        switch choice {
        case .copy: return Symbol.logAgain
        case .ask: return Symbol.notifications
        case .off: return Symbol.rest
        }
    }

    private var lateAction: String {
        switch presenter.choice {
        case .copy: return String(localized: "Copy It")
        case .ask: return String(localized: "Ask Me")
        case .off: return String(localized: "Leave It Off")
        }
    }

    // MARK: - A missed weigh-in

    private var missed: some View {
        PlanPage(title: String(localized: "Weigh-Ins"), subtitle: presenter.missedDay?.formatted(.dateTime.month(.abbreviated).day()) ?? "") {
            if presenter.found != nil {
                StageTitle(title: String(localized: "\(presenter.missedName) is in"))
                Text("Your trend has it already.").plateFont(.body).foregroundStyle(.inkSecondary)
            } else {
                StageTitle(title: String(localized: "You missed \(presenter.missedName)"))
                Text("Weighed in, but didn't log it?").plateFont(.body).foregroundStyle(.inkSecondary)
                ProgressNote(
                    symbol: Symbol.scaleWeight,
                    title: String(localized: "Only what the scale said"),
                    detail: String(localized: "A guess would bend your trend.")
                )
                ChoiceRow(
                    title: String(localized: "Look in Health"),
                    detail: presenter.askedHealth
                        ? String(localized: "nothing for that day so far")
                        : String(localized: "your scale may have sent it"),
                    symbol: Symbol.health,
                    isPicked: false
                ) { Task { await presenter.onHealthPressed() } }
                ChoiceRow(
                    title: String(localized: "I didn't weigh in"), detail: String(localized: "leave it empty"),
                    symbol: Symbol.hidden, isPicked: false
                ) { presenter.onLeavePressed() }
            }
        }
        .footAction(
            presenter.found == nil ? String(localized: "Put In \(presenter.missedName)'s Weight") : String(localized: "Done"),
            symbol: presenter.found == nil ? Symbol.add : Symbol.selected, isEnabled: !presenter.isSaving
        ) { presenter.onPutInPressed() }
    }
}

extension CoreBuilder {
    func habitHelpView(router: AnyRouter, delegate: HabitHelpDelegate) -> some View {
        HabitHelpView(presenter: HabitHelpPresenter(
            interactor: interactor, router: CoreRouter(router: router, builder: self), delegate: delegate
        ))
    }
}

extension CoreRouter {
    func showHabitHelpView(delegate: HabitHelpDelegate) {
        router.showScreen(.push) { router in
            builder.habitHelpView(router: router, delegate: delegate)
        }
    }

    func showLogWeightView(on date: Date) {
        router.showScreen(.sheetConfig(config: .half)) { router in
            builder.logWeightView(router: router, date: date)
        }
    }
}

#Preview("Reminder") {
    let builder = CoreBuilder(interactor: CoreInteractor(container: DevPreview.shared.container()))
    RouterView { builder.habitHelpView(router: $0, delegate: HabitHelpDelegate(page: .reminder)) }
}

#Preview("A day that gets away") {
    let builder = CoreBuilder(interactor: CoreInteractor(container: DevPreview.shared.container()))
    RouterView {
        builder.habitHelpView(router: $0, delegate: HabitHelpDelegate(page: .lateDay(HabitLog.LateDay(weekday: 7, kept: 2, weeks: 8))))
    }
}

#Preview("A missed weigh-in") {
    let builder = CoreBuilder(interactor: CoreInteractor(container: DevPreview.shared.container()))
    RouterView {
        builder.habitHelpView(router: $0, delegate: HabitHelpDelegate(page: .missedWeighIn(Date().addingTimeInterval(-5 * 86_400))))
    }
}
