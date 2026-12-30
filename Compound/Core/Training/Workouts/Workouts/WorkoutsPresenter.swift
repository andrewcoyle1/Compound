//
//  WorkoutsPresenter.swift
//  Compound
//
//  Created by Andrew Coyle on 21/10/2025.
//

import SwiftUI

@Observable
@MainActor
class WorkoutsPresenter {
    
    private let interactor: WorkoutsInteractor
    private let router: WorkoutsRouter

    enum Scope: CaseIterable {
        case all, plan

        var name: String {
            switch self {
            case .all: return String(localized: "All")
            case .plan: return String(localized: "In Your Plan")
            }
        }
    }

    /// Workouts of one plan, or the user's own.
    struct Group: Identifiable {
        let id: String
        let title: String
        let workouts: [WorkoutTemplateModel]
        var mesocycle: Mesocycle?
    }

    var scope: Scope = .all
    /// When each workout was last done, by its id.
    private(set) var lastDone: [String: Date] = [:]

    init(
        interactor: WorkoutsInteractor,
        router: WorkoutsRouter
    ) {
        self.interactor = interactor
        self.router = router
    }
    
    /// A mesocycle's day opened from here starts on its own, outside the mesocycle's schedule.
    func onWorkoutPressed(workout: WorkoutTemplateModel, mesocycle: Mesocycle?) {
        router.showWorkoutTemplateDetailView(
            delegate: WorkoutTemplateDetailDelegate(
                workoutTemplate: workout,
                mesocycleId: nil,
                onStartWorkoutPressed: { [weak self] in
                    Task { @MainActor in
                        self?.router.showWorkoutTrackerView()
                    }
                },
                mesocycle: mesocycle
            )
        )
    }

    /// The plan being followed first, then the user's own, their other plans, and the ready-made ones.
    func groups(from list: WorkoutListPresenterBuilder) -> [Group] {
        let activeId = interactor.activeMesocycleRun?.mesocycle.id
        let plans = list.mesocycles
            .filter { !Mesocycle.isEasyRound($0.id) }
            .map { Group(id: $0.id, title: $0.name, workouts: list.days(of: $0), mesocycle: $0) }
        let active = plans.filter { $0.id == activeId }
        guard scope == .all else { return active.filter { !$0.workouts.isEmpty } }
        let own = Group(id: "own", title: String(localized: "Your Workouts"), workouts: list.userWorkoutTemplates.filter(list.isShown))
        let ready = Group(id: "ready", title: String(localized: "Ready Made"), workouts: list.systemWorkoutTemplates.filter(list.isShown))
        return (active + [own] + plans.filter { $0.id != activeId } + [ready]).filter { !$0.workouts.isEmpty }
    }

    /// "~42 min · yesterday"
    func detail(of workout: WorkoutTemplateModel, in group: Group, now: Date = Date()) -> String {
        let sessions = interactor.workoutSessions
        let minutes = TodaysWorkoutCardPresenter.aboutText(TodaysWorkoutCardPresenter.estimatedDuration(of: workout, history: sessions))
        guard let when = when(workout, in: group, now: now) else { return minutes }
        return "\(minutes) · \(when)"
    }

    private func when(_ workout: WorkoutTemplateModel, in group: Group, now: Date) -> String? {
        if let run = interactor.activeMesocycleRun, run.mesocycle.id == group.id,
           MesocycleSchedule.progress(of: run, sessions: interactor.workoutSessions, now: now).next?.dayPlan.id == workout.id {
            return String(localized: "next up")
        }
        guard let date = lastDone[workout.id] else { return nil }
        let calendar = Calendar.current
        if calendar.isDate(date, inSameDayAs: now) { return String(localized: "today") }
        if let yesterday = calendar.date(byAdding: .day, value: -1, to: now), calendar.isDate(date, inSameDayAs: yesterday) {
            return String(localized: "yesterday")
        }
        return date.formatted(.dateTime.month(.abbreviated).day())
    }

    func onViewAppear() {
        lastDone = Dictionary(
            interactor.workoutSessions.filter(\.isFinishedWorkout).compactMap { session in session.workoutTemplateId.map { ($0, session.dateCreated) } },
            uniquingKeysWith: max
        )
        interactor.trackScreenEvent(event: Event.onAppear)
    }

    func onViewDisappear() {
        interactor.trackEvent(event: Event.onDisappear)
    }

    enum Event: LoggableEvent {
        case onAppear
        case onDisappear

        var eventName: String {
            switch self {
            case .onAppear:     return "WorkoutsView_Appear"
            case .onDisappear:  return "WorkoutsView_Disappear"
            }
        }

        var parameters: [String: Any]? { nil }

        var type: LogType { .analytic }
    }
}
