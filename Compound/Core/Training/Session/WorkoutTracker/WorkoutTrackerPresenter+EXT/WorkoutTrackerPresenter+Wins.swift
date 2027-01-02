//
//  WorkoutTrackerPresenter+Wins.swift
//  Compound
//
//  What a logged set is worth: a step up, the end of an exercise, or a record. Only the biggest one plays.
//

import Foundation

/// A set that beat everything done before it, and by how much.
struct SetRecord: Equatable {
    let setId: String
    let text: String
}

extension WorkoutTrackerPresenter {

    /// How long after it is logged a record still plays in. Coming back to the screen later only shows it.
    private static let recordPlaysFor: TimeInterval = 2

    /// The sounds a workout is about to need.
    static let wins: [LittleWin] = (1...4).map { LittleWin.setLogged(inARow: $0) } + [.exerciseDone, .record, .workoutFinished]

    func celebrate(_ set: WorkoutSetModel, in exerciseId: String, of session: WorkoutSessionModel) {
        guard let exercise = session.exercises.first(where: { $0.id == exerciseId }) else { return }
        readRecord(of: set, in: exerciseId, of: session)
        if record != nil {
            interactor.celebrate(.record)
        } else if ActiveWorkout.currentSet(in: exercise) == nil {
            interactor.celebrate(.exerciseDone)
        } else {
            interactor.celebrate(.setLogged(inARow: max(1, exercise.loggedSetCount)))
        }
    }

    func readRecord(of set: WorkoutSetModel, in exerciseId: String, of session: WorkoutSessionModel) {
        guard !set.isWarmup, let exercise = session.exercises.first(where: { $0.id == exerciseId }) else {
            record = nil
            return
        }
        record = WorkoutSessionHighlights
            .record(of: set.id, in: exercise, session: session, priorSessions: interactor.workoutSessions)
            .map { SetRecord(setId: set.id, text: $0) }
    }

    /// Until the next set is logged, or this one is taken back.
    var shownRecord: String? {
        guard let record, lastLogged?.set.id == record.setId else { return nil }
        return record.text
    }

    var isRecordNew: Bool {
        lastLogAt.map { Date().timeIntervalSince($0) < Self.recordPlaysFor } ?? false
    }
}
