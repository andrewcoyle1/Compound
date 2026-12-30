//
//  HabitDayView.swift
//  Compound
//

import SwiftUI

/// A day with too little food logged to be a day's food: was that everything, or is some of it missing?
struct HabitDayView: View {
    let presenter: HabitsPresenter

    var body: some View {
        PlanPage(title: String(localized: "Food"), subtitle: presenter.askedName) {
            StageTitle(title: presenter.askedTitle)
            Text(verbatim: presenter.askedDetail).plateFont(.body).foregroundStyle(.inkSecondary)
            WeekDays(days: HabitDays.days(of: presenter.askedWeek, presenter: presenter, ringed: presenter.asked))
            ForEach(HabitsPresenter.DayAnswer.allCases, id: \.self) { answer in
                ChoiceRow(
                    title: presenter.title(of: answer),
                    detail: presenter.detail(of: answer),
                    symbol: presenter.symbol(of: answer),
                    isPicked: answer == presenter.answer
                ) { presenter.onAnswerPressed(answer) }
            }
            ProgressNote(
                symbol: Symbol.coach,
                title: String(localized: "Half days don't count"),
                detail: String(localized: "Your burn is worked out from full days only."),
                method: .habitLine
            )
        }
        .footAction(
            presenter.answerTitle, symbol: presenter.symbol(of: presenter.answer), isEnabled: !presenter.isSaving
        ) { Task { await presenter.onAnswerConfirmed() } }
        // The rest of the day may have been logged from here.
        .onAppear { presenter.reload() }
    }
}

/// A year of one habit: a square a week, filled as far as the week was.
struct HabitYearView: View {
    let presenter: HabitsPresenter

    private let columns = Array(repeating: GridItem(.flexible(), spacing: Spacing.xs), count: 8)

    var body: some View {
        PlanPage(title: presenter.habit.name, subtitle: presenter.year.formatted(.number.grouping(.never))) {
            VStack(alignment: .leading, spacing: 0) {
                Figure(
                    presenter.yearReached.formatted(),
                    unit: String(localized: "of \(String(localized: "\(presenter.yearWeeks.count) weeks"))"),
                    font: .hero
                )
                Text("to the line").plateFont(.body).foregroundStyle(.inkSecondary)
            }
            .accessibilityElement(children: .combine)
            LazyVGrid(columns: columns, spacing: Spacing.xs) {
                ForEach(presenter.yearWeeks) { week in
                    Button { presenter.onYearWeekPressed(week) } label: { square(week) }
                        .buttonStyle(.platePress)
                        .accessibilityLabel(presenter.spoken(week))
                }
            }
            if let before = presenter.yearBefore {
                row(
                    before.year.formatted(.number.grouping(.never)),
                    detail: String(localized: "\(before.reached) weeks"),
                    symbol: Symbol.back
                ) { presenter.onYearMoved(by: -1) }
            }
            if presenter.hasYearAfter {
                row((presenter.year + 1).formatted(.number.grouping(.never)), detail: nil, symbol: "chevron.right") {
                    presenter.onYearMoved(by: 1)
                }
            }
        }
    }

    private func row(_ title: String, detail: String?, symbol: String, action: @escaping () -> Void) -> some View {
        ChoiceRow(title: title, detail: detail, symbol: symbol, isPicked: false, action: action)
    }

    private func square(_ week: HabitWeek) -> some View {
        let share = min(1, Double(week.count) / Double(HabitWeek.beads))
        return Color.surface
            .frame(height: PlateMetrics.target)
            .overlay(alignment: .bottom) {
                Group {
                    if week.isNow {
                        Rectangle().fill(.tint)
                    } else {
                        Rectangle().fill(Color.doneArea.opacity(week.isEnough ? 1 : PlateMetrics.leftOut))
                    }
                }
                .frame(height: PlateMetrics.target * share)
            }
            .overlay { if week.isAway, !week.isEnough { Color.quietFill } }
            .clipShape(.rect(cornerRadius: Radius.m, style: .continuous))
    }
}

/// Why the line is where it is.
struct HabitLineView: View {
    let presenter: HabitsPresenter

    var body: some View {
        PlanPage(title: String(localized: "Habits"), subtitle: String(localized: "what the line means")) {
            StageTitle(title: String(localized: "Why \(presenter.log.enough(presenter.habit)) of 7?"))
            Text("Enough to trust the figures, with room to miss.").plateFont(.body).foregroundStyle(.inkSecondary)
            VStack(spacing: Spacing.l) {
                line(.weighedIn, String(localized: "14 in 3 weeks"))
                line(.loggedFood, String(localized: "8 days in 10"))
                line(.trained, String(localized: "the goal you set"))
            }
            .padding(Spacing.l)
            .plateSurface()
            ProgressNote(
                symbol: Symbol.info,
                title: String(localized: "The first two are our choice"),
                detail: String(localized: "They're where the app starts to trust your burn. No study sets them."),
                method: .habitLine
            )
            ProgressNote(
                symbol: Symbol.knowledgeBase,
                title: String(localized: "A missed day"),
                detail: String(localized: "In a study of new habits, one missed chance made no real difference."),
                method: .habitLine
            )
            ProgressNote(
                symbol: Symbol.calendar,
                title: String(localized: "Weeks start on \(Self.weekStart)"),
                detail: String(localized: "It follows your iPhone: Settings, General, Language & Region.")
            )
            ChoiceRow(
                title: String(localized: "Change Your Workout Goal"),
                detail: String(localized: "\(presenter.log.workoutGoal) a week"),
                symbol: Symbol.goal,
                isPicked: false
            ) { presenter.onGoalPressed() }
        }
        .footAction(String(localized: "Got It"), symbol: Symbol.selected) { presenter.onDonePressed() }
    }

    private static var weekStart: String {
        Calendar.current.weekdaySymbols[Calendar.current.firstWeekday - 1]
    }

    private func line(_ habit: Habit, _ detail: String) -> some View {
        HStack(spacing: Spacing.l) {
            Image(systemName: habit.symbol).plateFont(.plateTitle).frame(width: ControlSize.icon).accessibilityHidden(true)
            VStack(alignment: .leading, spacing: Spacing.xxs) {
                Text(verbatim: habit.name).plateFont(.plateTitle)
                Text(verbatim: detail).plateFont(.detail).foregroundStyle(.inkSecondary)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            Text(presenter.log.enough(habit), format: .number).plateFont(.figure)
        }
        .accessibilityElement(children: .combine)
    }
}
