//
//  WorkoutTrackerPresenter+TenMinutes.swift
//  Compound
//
//  A ten-minute workout with its sets done: finish here, or do the rest after all.
//

import Foundation

extension WorkoutTrackerPresenter {

    var isTenMinutesUp: Bool { workoutSession.isShort == true && moment == .allDone }

    func loadRestOfWorkout() async {
        restOfWorkout = await interactor.restOfWorkout(workoutSession)
    }

    /// Everything left out comes back after what was done, and it is a whole workout from here.
    func onDoTheRestPressed() {
        guard let rest = restOfWorkout else { return }
        restOfWorkout = nil
        var session = workoutSession
        session.addBack(rest.planned)
        workoutSession = session
        loadPrevious(for: session.exercises)
        loadProgressionSuggestions()
        if let next = session.exercises.first(where: { !isComplete($0) }) { onExerciseSelected(next.id) }
        interactor.playHaptic(option: .selection)
        interactor.trackEvent(event: Event.restAdded)
        refreshLiveActivity()
    }
}
