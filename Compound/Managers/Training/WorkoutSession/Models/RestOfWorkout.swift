//
//  RestOfWorkout.swift
//  Compound
//

import Foundation

/// What a ten-minute workout left out.
struct RestOfWorkout {
    /// The whole workout as it would start now.
    let planned: WorkoutSessionModel
    /// Working sets still to do, and about how long they take.
    let sets: Int
    let minutes: Int

    /// Nil with nothing left out. `wholeDuration` is how long all of it usually takes, in seconds.
    init?(of session: WorkoutSessionModel, planned: WorkoutSessionModel, wholeDuration: TimeInterval) {
        let all = planned.exercises.reduce(0) { $0 + $1.workingSetCount }
        var whole = session
        whole.addBack(planned)
        let left = whole.exercises.reduce(0) { $0 + $1.workingSetCount } - session.exercises.reduce(0) { $0 + $1.workingSetCount }
        guard left > 0, all > 0 else { return nil }
        self.planned = planned
        sets = left
        minutes = TodaysWorkoutCardPresenter.aboutMinutes(wholeDuration * Double(left) / Double(all))
    }
}

extension WorkoutSessionModel {

    /// The sets and exercises `planned` has that this lacks, after what is here, in the plan's order. Sets
    /// already here stay as they are, and anything added by hand stays at the end.
    mutating func addBack(_ planned: WorkoutSessionModel) {
        isShort = nil
        var mine = exercises
        var whole = planned.exercises.sorted { $0.index < $1.index }.map { plan -> WorkoutExerciseModel in
            guard let place = mine.firstIndex(where: { $0.templateId == plan.templateId }) else { return plan }
            var exercise = mine.remove(at: place)
            let more = plan.sets.filter { !$0.isWarmup }.dropFirst(exercise.workingSets.count)
            exercise.sets += more
            exercise.supersetGroupId = plan.supersetGroupId
            return exercise
        } + mine
        for index in whole.indices {
            whole[index].index = index + 1
            for place in whole[index].sets.indices { whole[index].sets[place].index = place + 1 }
        }
        updateExercises(whole)
    }
}

extension CoreInteractor {
    func restOfWorkout(_ session: WorkoutSessionModel) async -> RestOfWorkout? {
        guard session.isShort == true, let id = session.workoutTemplateId else { return nil }
        let slot = activeMesocycleRun
            .filter { $0.mesocycle.id == session.mesocycleId }
            .flatMap { MesocycleSchedule.progress(of: $0, sessions: workoutSessions).next }
            .filter { $0.dayPlan.id == id }
        // By type, because async code otherwise picks the one that can wait for the server.
        let saved: (String) -> WorkoutTemplateModel? = getWorkoutTemplate(id:)
        guard let template = slot?.dayPlan ?? saved(id),
              var planned = try? await plannedSession(
                for: template, in: session.mesocycleId, microcycleIndex: slot.map { $0.cycleIndex + 1 }
              ) else { return nil }
        if session.isDeload == true { planned.applyDeload { deloadRounding(for: $0) } }
        let whole = TodaysWorkoutCardPresenter.estimatedDuration(of: template, history: workoutSessions)
        return RestOfWorkout(of: session, planned: planned, wholeDuration: whole)
    }
}

private extension Optional {
    func filter(_ isKept: (Wrapped) -> Bool) -> Wrapped? { flatMap { isKept($0) ? $0 : nil } }
}
