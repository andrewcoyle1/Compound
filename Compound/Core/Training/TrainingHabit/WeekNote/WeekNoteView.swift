//
//  WeekNoteView.swift
//  Compound
//

import SwiftUI

struct WeekNoteDelegate {
    let note: WeekNote
}

@MainActor
protocol WeekNoteInteractor: GlobalInteractor {
    var trainingHabit: TrainingHabit? { get }
    var weeklyStreak: WeeklyStreak { get }
    func nextPlannedWorkout(with finished: WorkoutSessionModel?) -> (name: String, minutes: Int)?
}

extension CoreInteractor: WeekNoteInteractor { }

/// Opened once in a new week, when the one before came up short: a spare filled it, or the run ended and is theirs.
@Observable
@MainActor
final class WeekNotePresenter {
    let note: WeekNote
    private let interactor: WeekNoteInteractor
    private let router: GlobalRouter

    init(interactor: WeekNoteInteractor, router: GlobalRouter, delegate: WeekNoteDelegate) {
        self.interactor = interactor
        self.router = router
        note = delegate.note
    }

    func onViewAppear() { interactor.trackScreenEvent(event: Event.onAppear) }

    func onDonePressed() { router.dismissScreen() }

    var goal: Int { interactor.weeklyStreak.goal }
    var best: Int { interactor.weeklyStreak.best }

    private var nextName: String? { interactor.nextPlannedWorkout(with: nil)?.name }

    /// "Pull Day is next, after work."
    var nextText: String {
        let workout = nextName ?? String(localized: "Your workout")
        guard let cue = interactor.trainingHabit?.cueInside else { return String(localized: "\(workout) is next.") }
        return String(localized: "\(workout) is next, \(cue).")
    }

    var nextTitle: String { nextName.map { String(localized: "\($0) is next") } ?? String(localized: "Your workout is next") }

    enum Event: LoggableEvent {
        case onAppear
        var eventName: String { "WeekNoteView_Appear" }
        var parameters: [String: Any]? { nil }
        var type: LogType { .analytic }
    }
}

struct WeekNoteView: View {
    @State var presenter: WeekNotePresenter

    var body: some View {
        PlanPage(title: "", subtitle: "") {
            switch presenter.note.ending {
            case .filled(let run, let spares, let nextAt): filled(run: run, spares: spares, nextAt: nextAt)
            case .ended(let run): ended(run: run)
            }
        }
        .footAction(String(localized: "Go to Today"), symbol: Symbol.selected) { presenter.onDonePressed() }
        .onAppear { presenter.onViewAppear() }
    }

    @ViewBuilder
    private func filled(run: Int, spares: Int, nextAt: Int?) -> some View {
        SparePlates(held: spares)
        StageTitle(title: String(localized: "Still \(run) weeks in a row"))
        StageMessage(String(localized: "Last week came up short of \(presenter.goal), so a spare filled the gap."))
        ProgressNote(
            symbol: Symbol.spareWeek, title: String(localized: "\(spares) spare weeks left"),
            detail: nextAt.map { String(localized: "The next comes at \($0) weeks.") }, method: .weeklySessionGoal
        )
        ProgressNote(symbol: Symbol.calendar, title: String(localized: "A new week starts"), detail: presenter.nextText)
    }

    @ViewBuilder
    private func ended(run: Int) -> some View {
        HStack(spacing: Spacing.l) {
            MilestonePlate(milestone: Milestone(kind: .weeks, count: run, isEarned: true), size: 150)
            MilestonePlate(milestone: Milestone(kind: .weeks, count: 1, isEarned: false), size: 150)
        }
        .frame(maxWidth: .infinity)
        .padding(.vertical, Spacing.l)
        StageTitle(title: String(localized: "\(run) weeks. That stays yours."))
        StageMessage(String(localized: "Last week came up short and there was no spare, so a new run starts here."))
        ProgressNote(
            symbol: Symbol.personalRecord, title: String(localized: "Your best is \(presenter.best) weeks"),
            detail: String(localized: "Your plates stay on your rack."), method: .weeklySessionGoal
        )
        ProgressNote(symbol: Symbol.calendar, title: presenter.nextTitle, detail: String(localized: "Ten minutes is a fine first one."))
    }
}

extension CoreBuilder {
    func weekNoteView(router: AnyRouter, delegate: WeekNoteDelegate) -> some View {
        WeekNoteView(presenter: WeekNotePresenter(
            interactor: interactor, router: CoreRouter(router: router, builder: self), delegate: delegate
        ))
    }
}

extension CoreRouter {
    func showWeekNoteView(delegate: WeekNoteDelegate) {
        router.showScreen(.sheet) { router in
            builder.weekNoteView(router: router, delegate: delegate)
        }
    }
}

#Preview("A spare filled it") { WeekNotePreview(ending: .filled(run: 8, spares: 1, nextSpareAt: 12)) }
#Preview("The run ended") { WeekNotePreview(ending: .ended(run: 11)) }

private struct WeekNotePreview: View {
    let ending: WeekNote.Ending

    var body: some View {
        let builder = CoreBuilder(interactor: CoreInteractor(container: DevPreview.shared.container()))
        RouterView { builder.weekNoteView(router: $0, delegate: WeekNoteDelegate(note: WeekNote(week: .now, ending: ending))) }
    }
}

extension WeekNote {
    /// For previews and screenshots.
    init(week: Date, ending: Ending) {
        self.week = week
        self.ending = ending
    }
}
