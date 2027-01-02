//
//  PlanBreakView.swift
//  Compound
//

import SwiftUI

/// How long a break before the next block is. Compound's own choices.
enum PlanBreak: Int, CaseIterable {
    case threeDays = 3, week = 7, twoWeeks = 14

    var title: String {
        switch self {
        case .threeDays: return String(localized: "3 days")
        case .week: return String(localized: "1 week")
        case .twoWeeks: return String(localized: "2 weeks")
        }
    }

    var actionTitle: String {
        switch self {
        case .threeDays: return String(localized: "Rest for 3 Days")
        case .week: return String(localized: "Rest for a Week")
        case .twoWeeks: return String(localized: "Rest for 2 Weeks")
        }
    }

    /// Nine in the morning of the day it ends.
    func end(from now: Date, calendar: Calendar = .current) -> Date {
        let day = calendar.date(byAdding: .day, value: rawValue, to: calendar.startOfDay(for: now)) ?? now
        return calendar.date(bySettingHour: 9, minute: 0, second: 0, of: day) ?? day
    }
}

/// A break before the next block. The block stays where it is, waiting.
struct PlanBreakView: View {
    let presenter: BlockEndPresenter

    var body: some View {
        PlanPage(title: presenter.ended?.next?.name ?? presenter.ended?.macrocycle.name ?? "", subtitle: String(localized: "a break first")) {
            StageTitle(title: String(localized: "Want a break first?"))
            Text("Nothing runs while you're away.").plateFont(.body).foregroundStyle(.inkSecondary)
            ForEach(PlanBreak.allCases, id: \.self) { length in
                ChoiceRow(
                    title: length.title,
                    detail: length.end(from: Date()).formatted(.dateTime.weekday(.wide).month(.abbreviated).day()),
                    symbol: Symbol.rest,
                    isPicked: presenter.breakLength == length
                ) { presenter.onBreakLengthPressed(length) }
            }
            ProgressNote(
                symbol: Symbol.notifications,
                title: String(localized: "We'll remind you once"),
                detail: String(localized: "On the day it ends, if notifications are on.")
            )
            ProgressNote(
                symbol: Symbol.streak,
                title: String(localized: "Your run of weeks"),
                detail: String(localized: "A week with nothing in it doesn't end a run. A short one does, once no spare is left."),
                method: .weeklySessionGoal
            )
        }
        .footAction(presenter.breakLength.actionTitle, symbol: Symbol.rest, isEnabled: !presenter.isStarting) {
            Task { await presenter.onBreakPressed() }
        }
        .reducedMotionAnimation(.plate, value: presenter.breakLength)
    }
}
