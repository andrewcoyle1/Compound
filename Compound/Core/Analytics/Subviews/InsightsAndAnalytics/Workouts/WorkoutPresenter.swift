//
//  WorkoutPresenter.swift
//  Compound
//
//  Created by Cursor on 07/02/2026.
//

import SwiftUI

/// Each workout of the round beside what that same workout usually comes to. Without a plan, this week
/// beside the weeks before it.
@Observable
@MainActor
class WorkoutPresenter {

    /// A workout done, the one that is next, or one still to come.
    struct Row: Identifiable, Equatable {
        let id: String
        let name: String
        let day: String
        /// Nil when it isn't done, or its figure can't be trusted.
        let amount: Double?
        let parts: [Double]
        let usual: Double?
        let sessionId: String?
        var isBack = false

        var isDone: Bool { sessionId != nil }
    }

    struct Page {
        var subtitle = ""
        var rows: [Row] = []
        /// The usual week, without a plan.
        var usualWeek: Double?
        var hasPlan = false
        var isEasy = false
        /// The days off before the round, when they were a break.
        var daysOff: Int?
        /// The next workout of the round under way.
        var next: MicrocycleItem?

        var done: [Row] { rows.filter(\.isDone) }
        var total: Double { done.compactMap(\.amount).reduce(0, +) }
        /// What the longest bar stands for, with room after it.
        var scale: Double { max(rows.flatMap { [$0.amount, $0.usual] }.compactMap { $0 }.max() ?? 0, 1) * 1.12 }
    }

    /// What a row or the page has to say.
    struct Note: Identifiable, Equatable {
        let title: String
        var detail: String?
        var id: String { title }
    }

    let interactor: WorkoutInteractor
    let router: WorkoutRouter
    /// The round, and how its next workout starts: the Training tab's own.
    let plan: ActiveMesocyclePresenter
    let now: () -> Date
    let calendar: Calendar

    private(set) var measure: LoadMeasure = .hardSets
    private(set) var pickedId: String?

    init(
        interactor: WorkoutInteractor,
        router: WorkoutRouter,
        plan: ActiveMesocyclePresenter,
        calendar: Calendar = .current,
        now: @escaping () -> Date = Date.init
    ) {
        self.interactor = interactor
        self.router = router
        self.plan = plan
        self.calendar = calendar
        self.now = now
    }

    var log: WorkoutLog { WorkoutLog(sessions: interactor.workoutSessions) }
    var isPounds: Bool { interactor.currentUser?.submittedWeightUnitPreference == .pounds }

    // MARK: - The page

    func page(_ log: WorkoutLog) -> Page {
        guard interactor.endedBlock == nil, let mesocycle = interactor.activeMesocycle else { return week(log) }
        let items = plan.microcycleItems(mesocycle: mesocycle).filter { !$0.isRest && !$0.isBeforeStart }
        guard !items.isEmpty else { return week(log) }
        return round(items, log: log)
    }

    private func round(_ items: [MicrocycleItem], log: WorkoutLog) -> Page {
        let sessions = Dictionary(log.sessions.map { ($0.id, $0) }, uniquingKeysWith: { first, _ in first })
        let done = items.compactMap { $0.completedSessionId.flatMap { sessions[$0] } }
        let daysOff = done.min { $0.dateCreated < $1.dateCreated }.flatMap { log.breakBefore($0, calendar: calendar) }
        let next = plan.next(in: items)
        let rows = items.map { item -> Row in
            guard let session = item.completedSessionId.flatMap({ sessions[$0] }) else {
                return Row(
                    id: item.id, name: item.workoutTemplate.name,
                    day: item.isSkipped ? String(localized: "skipped") : item.id == next?.id ? String(localized: "next") : String(localized: "later"),
                    amount: nil, parts: [],
                    usual: item.isSkipped ? nil : log.usual(of: item.workoutTemplate.id, isEasy: plan.isDeloadCycle, before: now(), measure),
                    sessionId: nil
                )
            }
            return row(session, log: log, isBack: daysOff != nil)
        }
        let number = plan.displayedCycleIndex + 1
        return Page(
            subtitle: String(localized: "round \(number), \(done.count) of \(items.count) done"),
            rows: rows, hasPlan: true, isEasy: plan.isDeloadCycle, daysOff: daysOff, next: next
        )
    }

    private func week(_ log: WorkoutLog) -> Page {
        guard let week = calendar.dateInterval(of: .weekOfYear, for: now()) else { return Page() }
        let sessions = log.sessions.filter { week.contains($0.dateCreated) }
        return Page(
            subtitle: String(localized: "this week"),
            rows: sessions.map { row($0, log: log, isBack: false) },
            usualWeek: log.usualWeek(before: week, calendar: calendar, measure)
        )
    }

    private func row(_ session: WorkoutSessionModel, log: WorkoutLog, isBack: Bool) -> Row {
        Row(
            id: session.id, name: session.name,
            day: session.dateCreated.formatted(.dateTime.weekday(.abbreviated).day()),
            amount: log.amount(of: session, measure), parts: log.parts(of: session, measure),
            usual: isBack ? nil : log.usual(
                of: session.workoutTemplateId, isEasy: session.isDeload ?? false, before: session.dateCreated, measure
            ),
            sessionId: session.id, isBack: isBack
        )
    }

    var year: WorkoutYear { WorkoutYear(log: log, now: now(), calendar: calendar) }

    /// How the last workout's sets were counted, and which it was.
    var lastTally: (name: String, tally: SetTally)? {
        log.sessions.last.map { session in
            let day = session.dateCreated.formatted(.dateTime.weekday(.wide))
            return (String(localized: "\(session.name), \(day)"), SetTally(session))
        }
    }

    // MARK: - Actions

    func onViewAppear() {
        interactor.trackScreenEvent(event: Event.onAppear)
    }

    func onViewDisappear() {
        interactor.trackEvent(event: Event.onDisappear)
    }

    func onMeasurePicked(_ measure: LoadMeasure) {
        guard measure != self.measure else { return }
        self.measure = measure
        interactor.trackEvent(event: Event.measurePicked(measure))
    }

    func onRowPressed(_ row: Row) {
        guard row.isDone else { return }
        pickedId = pickedId == row.id ? nil : row.id
        interactor.trackEvent(event: Event.workoutPicked)
    }

    func onSeeWorkoutPressed(_ row: Row) {
        guard let session = interactor.workoutSessions.first(where: { $0.id == row.sessionId }) else { return }
        router.showWorkoutSessionDetailView(delegate: WorkoutSessionDetailDelegate(workoutSession: session))
    }

    func onFootPressed(_ page: Page) {
        if let next = page.next {
            plan.onStartPressed(next)
        } else if page.hasPlan {
            router.showWorkoutHistoryView()
        } else {
            router.showWorkoutsView(delegate: WorkoutsDelegate())
        }
    }

    func onWhatCountsPressed() { router.showWhatCountsView(presenter: self) }
    func onYearPressed() { router.showWorkoutYearView(presenter: self) }
    func onMusclesPressed() { router.showMuscleGroupsView(delegate: MuscleGroupsDelegate()) }
    func onPastWorkoutsPressed() { router.showWorkoutHistoryView() }
    func onDonePressed() { router.dismissScreen() }

    func onAskCoachPressed() {
        router.showCoach(context: CoachContext(kind: .weeklyReview, title: String(localized: "Workouts")))
    }
}

extension WorkoutPresenter {
    enum Event: LoggableEvent {
        case onAppear
        case onDisappear
        case measurePicked(LoadMeasure)
        case workoutPicked

        var eventName: String {
            switch self {
            case .onAppear: return "WorkoutView_Appear"
            case .onDisappear: return "WorkoutView_Disappear"
            case .measurePicked: return "WorkoutView_Measure_Picked"
            case .workoutPicked: return "WorkoutView_Workout_Picked"
            }
        }

        var parameters: [String: Any]? {
            guard case .measurePicked(let measure) = self else { return nil }
            return ["measure": String(describing: measure)]
        }

        var type: LogType { .analytic }
    }
}
