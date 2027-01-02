//
//  AfterWorkoutView.swift
//  Compound
//

import SwiftUI

/// After the summary: the workout's plate goes on the week's bar, and then the week, the spare or the
/// milestone it brought.
struct AfterWorkoutView: View {
    @State var presenter: AfterWorkoutPresenter

    var body: some View {
        PlanPage(title: "", subtitle: "") {
            VStack(alignment: .leading, spacing: Spacing.l) {
                switch presenter.step {
                case .bar: bar
                case .week: week
                case .spare: spare
                case .milestone(let milestone): reached(milestone)
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .entersStage(from: presenter.place == 0 ? 0 : StageMetrics.travel)
            .id(presenter.place)
        }
        .footActions(foldsBesideTab: true) {
            if presenter.asksAboutBreak {
                HStack(spacing: Spacing.s) {
                    Button("I’m Back", systemImage: Symbol.backFromBreak) { presenter.onBackPressed() }.buttonStyle(.platePrimaryWide)
                    Button("Stay Away") { presenter.onNextPressed() }.buttonStyle(.plateQuietWide)
                }
            } else {
                Button(presenter.actionTitle, systemImage: Symbol.selected) { presenter.onNextPressed() }.buttonStyle(.platePrimaryWide)
            }
        }
        .navigationBarBackButtonHidden()
        .onAppear { presenter.onViewAppear() }
        .task { await presenter.onWholeTask() }
    }

    private func weekBar(isLarge: Bool) -> some View {
        WeekPlateBar(plates: presenter.after.plates, goal: presenter.after.streak.goal, isLarge: isLarge, spoken: presenter.barSpoken)
    }

    @ViewBuilder
    private var bar: some View {
        let note = presenter.sessionNote
        HStack {
            Figure(presenter.after.streak.sessionsThisWeek.formatted(), unit: presenter.goalText, font: .hero)
            if presenter.after.fillsWeek {
                Spacer(minLength: Spacing.s)
                HoppingMark(delay: WeekPlateBar.lastNote).burstsPlates(after: WeekPlateBar.lastNote)
            }
        }
        weekBar(isLarge: true)
        if let back = presenter.breakUntil {
            StageTitle(title: String(localized: "You trained on your break"))
            StageMessage(String(localized: "It counts for you. Friends still see you as away."))
            ProgressNote(
                symbol: Symbol.away, title: String(localized: "Back already?"),
                detail: String(localized: "Your break runs until \(CircleWords.date(back)).")
            )
        } else {
            StageTitle(title: presenter.barTitle)
            if let detail = presenter.barDetail { StageMessage(detail) }
            ProgressNote(
                symbol: presenter.after.isShort ? Symbol.rest : presenter.isLighterDay ? Symbol.lighter : Symbol.equipment, title: note.title, detail: note.detail,
                method: presenter.after.isShort ? .shortWorkout : presenter.isLighterDay ? .lighterDay : nil
            )
            if let whole = presenter.wholeTitle {
                ProgressNote(symbol: Symbol.equipment, title: whole, detail: String(localized: "Where you left it."))
            }
        }
        if let friends = presenter.friendsBar { FriendsBarCard(friends: friends) }
    }

    @ViewBuilder
    private var week: some View {
        StageFigure(value: presenter.after.streak.weeks.formatted(), label: presenter.weeksText, method: .weeklySessionGoal)
        weekBar(isLarge: false)
        StageTitle(title: String(localized: "The week is on the bar"))
        if let identity = presenter.weekIdentity { StageMessage(identity) }
        ProgressNote(symbol: Symbol.equipment, title: presenter.weekDetail, detail: presenter.barSpoken)
        ProgressNote(symbol: Symbol.spareWeek, title: presenter.sparesText, detail: presenter.sparesDetail)
    }

    @ViewBuilder
    private var spare: some View {
        SparePlates(held: presenter.after.streak.spares, isNew: true)
        StageTitle(title: String(localized: "A spare week"))
        StageMessage(String(localized: "If a week comes up short, a spare fills the gap and your run goes on. You don't have to do anything."))
        ProgressNote(
            symbol: Symbol.streak, title: String(localized: "One for every \(WeeklyStreak.weeksPerSpare) weeks at your line"),
            detail: String(localized: "Two is the most you can hold."), method: .weeklySessionGoal
        )
        ProgressNote(
            symbol: Symbol.restDay, title: String(localized: "A week off doesn't need one"),
            detail: String(localized: "A week with nothing in it never ends a run.")
        )
    }

    @ViewBuilder
    private func reached(_ milestone: Milestone) -> some View {
        MilestonePlate(milestone: milestone, size: 280)
            .spinsToRest()
            .burstsPlates(after: SpinningPlate.length)
            .frame(maxWidth: .infinity)
            .padding(.vertical, Spacing.l)
        StageTitle(title: milestone.title)
        if let detail = presenter.milestoneDetail { StageMessage(detail) }
        ProgressNote(
            symbol: Symbol.personalRecord, title: String(localized: "It’s on your bar"),
            detail: String(localized: "Your profile keeps every plate, and the day you earned it.")
        )
    }
}

/// Spare weeks held, out of the two there can be.
struct SparePlates: View {
    let held: Int
    /// The last of them was just earned, and drops in.
    var isNew = false

    private enum Metrics {
        static let size = CGSize(width: 62, height: 170)
        static let radius: CGFloat = 16
    }

    var body: some View {
        HStack(spacing: Spacing.m) {
            ForEach(0..<WeeklyStreak.mostSpares, id: \.self) { place in
                let plate = Color.clear
                    .frame(width: Metrics.size.width, height: Metrics.size.height)
                    .background {
                        if place < held {
                            RoundedRectangle(cornerRadius: Metrics.radius, style: .continuous).fill(Color.doneMark)
                        } else {
                            DashedOutline(radius: Metrics.radius)
                        }
                    }
                    .overlay {
                        if place < held {
                            Image(systemName: Symbol.spareWeek).plateFont(.figure).foregroundStyle(.onDone)
                        }
                    }
                if isNew, place == held - 1 { plate.settles(1) } else { plate }
            }
        }
        .frame(maxWidth: .infinity)
        .padding(.vertical, Spacing.xl)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(Text("\(held) spare weeks"))
    }
}

extension CoreBuilder {
    func afterWorkoutView(router: AnyRouter, delegate: AfterWorkoutDelegate) -> some View {
        AfterWorkoutView(presenter: AfterWorkoutPresenter(
            interactor: interactor, router: CoreRouter(router: router, builder: self), delegate: delegate
        ))
    }
}

extension CoreRouter {
    func showAfterWorkoutView(delegate: AfterWorkoutDelegate) {
        router.showScreen(.push) { router in
            builder.afterWorkoutView(router: router, delegate: delegate)
        }
    }
}

#Preview("A small plate") { AfterWorkoutPreview(weeks: 2, workouts: 2, isShort: true) }
#Preview("A week, a spare and a plate") { AfterWorkoutPreview(weeks: 3, workouts: 3, isShort: false) }

private struct AfterWorkoutPreview: View {
    let weeks: Int
    let workouts: Int
    let isShort: Bool

    var body: some View {
        let builder = CoreBuilder(interactor: CoreInteractor(container: DevPreview.shared.container()))
        RouterView { router in
            Group {
                if let after = AfterWorkout.sample(weeksBefore: weeks, workouts: workouts, isShort: isShort) {
                    builder.afterWorkoutView(router: router, delegate: AfterWorkoutDelegate(after: after))
                }
            }
        }
    }
}

extension AfterWorkout {
    /// `weeksBefore` weeks of three, and `workouts` this week, the last of them just finished. For previews and
    /// screenshots.
    @MainActor
    static func sample(weeksBefore: Int, workouts: Int, isShort: Bool, now: Date = Date()) -> AfterWorkout? {
        let calendar = Calendar.current
        guard let week = calendar.dateInterval(of: .weekOfYear, for: now)?.start else { return nil }
        func session(_ week: Date, _ place: Int, isShort: Bool = false) -> WorkoutSessionModel {
            // Minutes apart, so that they all fit in a week that has only just begun.
            var session = WorkoutSessionModel(
                id: "\(week.timeIntervalSince1970)-\(place)", authorId: "sample", name: "Push Day",
                dateCreated: week.addingTimeInterval(Double(place) * 60), endedAt: week.addingTimeInterval(Double(place) * 60 + (isShort ? 600 : 2_500)),
                exercises: WorkoutSessionModel.mock.exercises
            )
            session.isShort = isShort ? true : nil
            return session
        }
        let past = (1...max(weeksBefore, 1)).flatMap { back in
            weeksBefore == 0 ? [] : (0..<3).map { session(week.addingTimeInterval(Double(-back) * 604_800), $0) }
        }
        let sofar = (0..<max(workouts - 1, 0)).map { session(week, $0) }
        return AfterWorkout(
            session: session(week, workouts - 1, isShort: isShort), sessions: past + sofar, goal: 3,
            identity: TrainingHabit.trainsWeekly(3), now: now
        )
    }
}
