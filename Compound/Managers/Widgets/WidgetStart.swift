//
//  WidgetStart.swift
//  Compound
//
//  The wide widget's Start button: begins today's workout as Today's card does, on its own
//  microcycle's targets and as light as the card says (`LightDay`).
//

import Foundation

@MainActor
protocol WidgetStartInteractor: WorkoutStartInteractor, TrainingHabitReading {
    var activeMesocycleRun: MesocycleSchedule.Run? { get }
    var workoutSessions: [WorkoutSessionModel] { get }
}

extension CoreInteractor: WidgetStartInteractor {
    func startTodaysWorkout(isShort: Bool) async throws -> Bool {
        try await startTodaysWorkout(isShort: isShort, now: Date())
    }
}

extension WidgetStartInteractor {

    /// Read again here rather than trusting what the widget drew, which can be hours old. False once today's
    /// workout is done, with no plan or a workout already under way, and on a rest day, unless it is one of
    /// the days picked to train on.
    func startTodaysWorkout(isShort: Bool = false, now: Date) async throws -> Bool {
        guard activeSession == nil, let run = activeMesocycleRun,
              let item = MesocycleSchedule.todayItem(run: run, sessions: workoutSessions, now: now) else { return false }
        var start: (plan: WorkoutTemplateModel, cycle: Int?)?
        if !item.dayPlan.exercises.isEmpty {
            if !item.isCompleted { start = (item.dayPlan, item.cycleIndex) }
        } else if trainingAgenda(now: now)?.waitsToday == true,
                  let next = MesocycleSchedule.progress(of: run, sessions: workoutSessions, now: now).next {
            start = (next.dayPlan, next.cycleIndex + 1)
        }
        guard let start else { return false }
        try await startWorkout(
            for: start.plan,
            in: run.mesocycle.id,
            microcycleIndex: start.cycle,
            isDeloadCycle: lightDay(for: start.plan.id, round: start.cycle, of: run.mesocycle, now: now) != nil
        )
        if isShort { keepActiveSessionShort() }
        return true
    }
}
