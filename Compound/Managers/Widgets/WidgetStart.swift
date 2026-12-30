//
//  WidgetStart.swift
//  Compound
//
//  The wide widget's Start button: begins today's workout as Today's card does, on its own
//  microcycle's targets and with a deload's cut.
//

import Foundation

@MainActor
protocol WidgetStartInteractor: WorkoutStartInteractor {
    var activeMesocycleRun: MesocycleSchedule.Run? { get }
    var workoutSessions: [WorkoutSessionModel] { get }
}

extension CoreInteractor: WidgetStartInteractor {
    func startTodaysWorkout() async throws -> Bool {
        try await startTodaysWorkout(now: Date())
    }
}

extension WidgetStartInteractor {

    /// Read again here rather than trusting what the widget drew, which can be hours old. False on a
    /// rest day, once today's workout is done, and with no plan or a workout already under way.
    func startTodaysWorkout(now: Date) async throws -> Bool {
        guard activeSession == nil, let run = activeMesocycleRun,
              let item = MesocycleSchedule.todayItem(run: run, sessions: workoutSessions, now: now),
              !item.isCompleted, !item.dayPlan.exercises.isEmpty else { return false }
        try await startWorkout(
            for: item.dayPlan,
            in: run.mesocycle.id,
            microcycleIndex: item.cycleIndex,
            isDeloadCycle: item.cycleIndex.map { MesocycleSchedule.isDeload(cycleIndex: $0, of: run.mesocycle) } ?? false
        )
        return true
    }
}
