//
//  ActiveWorkout+PrimarySlot.swift
//  Compound
//
//  The button at the foot of the tracker: what it does at a given moment, and when a tap on it
//  counts. It only ever moves the workout on. It never skips a rest, so a double tap or a tap as the
//  rest runs out can't do something the person did not see: logging early is what ends a rest.
//

import Foundation

extension ActiveWorkout {

    /// What the bottom button does.
    enum SlotAction: Equatable {
        case log(exerciseId: String, setId: String)
        /// A timed set starts its clock, and the clock's stop logs it.
        case startHold(exerciseId: String, setId: String)
        case stopHold(exerciseId: String, setId: String)
        case finish
        case resume
    }

    /// How long after a set is logged the button ignores taps: long enough for a double tap, or a
    /// second thought, not to log the set after it.
    static let logLockout: TimeInterval = 0.9

    /// How long after the button changed for any other reason a tap on it is ignored.
    static let slotTapLockout: TimeInterval = 0.4

    /// The set the button logs, wherever it is: the open exercise's, its superset partner's, or the
    /// next exercise's once this one is done.
    static func nextLog(in exercises: [WorkoutExerciseModel], currentExerciseId: String?) -> (exerciseId: String, setId: String)? {
        switch primaryAction(exercises: exercises, currentExerciseId: currentExerciseId) {
        case let .logSet(exerciseId, setId)?:
            return (exerciseId, setId)
        case let .next(exerciseId)?:
            guard let block = blocks(exercises).first(where: { $0.contains(exerciseId) }) else { return nil }
            return nextSet(inBlock: block, of: exercises, from: block.firstIndex(of: exerciseId) ?? 0)
        case .finish?, nil:
            return nil
        }
    }

    /// Paused, the button resumes; while a set is held it stops the clock; otherwise it does the
    /// workout's next step, resting or not. `startsClock` is a timed set whose time isn't typed.
    static func slotAction(
        next: (exerciseId: String, setId: String)?,
        canFinish: Bool,
        isPaused: Bool,
        startsClock: Bool,
        holdingSetId: String?
    ) -> SlotAction? {
        if isPaused { return .resume }
        guard let next else { return canFinish ? .finish : nil }
        if holdingSetId == next.setId { return .stopHold(exerciseId: next.exerciseId, setId: next.setId) }
        return startsClock
            ? .startHold(exerciseId: next.exerciseId, setId: next.setId)
            : .log(exerciseId: next.exerciseId, setId: next.setId)
    }

    /// Whether a tap at `now` counts. The second one is keyed on the action, not its label, which
    /// changes as the set's figures do.
    static func acceptsTap(lastLogAt: Date?, lastActionChangeAt: Date?, now: Date) -> Bool {
        if let lastLogAt, now.timeIntervalSince(lastLogAt) < logLockout { return false }
        if let lastActionChangeAt, now.timeIntervalSince(lastActionChangeAt) < slotTapLockout { return false }
        return true
    }
}
