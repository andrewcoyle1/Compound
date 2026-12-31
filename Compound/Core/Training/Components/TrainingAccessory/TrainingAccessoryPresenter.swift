//
//  TrainingAccessoryPresenter.swift
//  Compound
//
//  Created by Andrew Coyle on 21/10/2025.
//

import SwiftUI

@Observable
@MainActor
class TrainingAccessoryPresenter {
    
    private let interactor: TrainingAccessoryInteractor
    private let router: TrainingAccessoryRouter

    var activeSession: WorkoutSessionModel? {
        interactor.activeSession
    }
    
    init(
        interactor: TrainingAccessoryInteractor,
        router: TrainingAccessoryRouter
    ) {
        self.interactor = interactor
        self.router = router
    }
    
    /// The set the tracker's button would log, on the exercise it was left on.
    var next: StageSet? {
        guard let session = interactor.activeSession else { return nil }
        let focus = interactor.loadScreenState(sessionId: session.id).focusExerciseId
        let current = session.exercises.first { $0.id == focus } ?? session.exercises.first { ActiveWorkout.currentSet(in: $0) != nil }
        guard let next = ActiveWorkout.nextLog(in: session.exercises, currentExerciseId: current?.id),
              let exercise = session.exercises.first(where: { $0.id == next.exerciseId }),
              let set = exercise.sets.first(where: { $0.id == next.setId }) else { return nil }
        return StageSet(exercise: exercise, set: set)
    }

    /// The next set's exercise, or the workout with nothing left to do in it.
    var title: String { next?.exercise.name ?? interactor.activeSession?.name ?? "" }

    /// "then set 3" while resting, else "Set 3 of 4".
    var detail: String? {
        guard let session = interactor.activeSession, !session.exercises.isEmpty else { return nil }
        guard let next else { return String(localized: "every set is done") }
        if next.set.isWarmup {
            return rest == nil ? String(localized: "Warm-up set") : String(localized: "then \(String(localized: "a warm-up"))")
        }
        let number = next.exercise.workingSetNumber(for: next.set)
        guard rest != nil else { return String(localized: "Set \(number) of \(next.exercise.workingSetCount)") }
        return String(localized: "then \(String(localized: "set \(number)"))")
    }

    /// The rest that is running.
    var rest: ClosedRange<Date>? {
        guard let end = interactor.restEndTime, Date() < end else { return nil }
        // Begun before a relaunch, its start may be unknown: it drains from now.
        return min(interactor.restStartedAt ?? Date(), end)...end
    }

    func reopenActiveSession() {
        router.showWorkoutTrackerView()
    }
}
