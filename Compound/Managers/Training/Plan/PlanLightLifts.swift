//
//  PlanLightLifts.swift
//  Compound
//
//  Which of the program's workouts the training plan makes lighter. The plan says only that a day is for a light lift;
//  the workout is still the program's next one.
//

import Foundation

extension RacePlan {
    /// The plan has a lift that day, a light one, and it wasn't left out.
    func hasLightLift(on day: String, weeks records: [PlanWeekRecord]) -> Bool {
        guard let week = week(of: day) else { return false }
        return week.week.shown(with: records.first { $0.id == week.id }).contains {
            $0.session.day == day && $0.session.kind == .lift && $0.session.effort == .light && !$0.isSkipped
        }
    }
}

extension TrainingPlanManager {

    /// The workout that is lighter today, and tomorrow's, as the widgets show both. Once the day's lift is done it stays
    /// the one that was light, so the workout after it is whole. Worked out each time and never saved.
    func lightWorkouts(of run: MesocycleSchedule.Run?, sessions: [WorkoutSessionModel], now: Date = Date()) -> [LighterAsk] {
        guard isOffered, let run, let racePlan else { return [] }
        let tomorrow = Calendar.current.date(byAdding: .day, value: 1, to: Calendar.current.startOfDay(for: now))
        return [now, tomorrow].compactMap { date in
            guard let date, racePlan.hasLightLift(on: date.dayKey, weeks: weeks) else { return nil }
            if let done = MesocycleSchedule.todayItem(run: run, sessions: sessions, now: date), done.isCompleted,
               !done.dayPlan.exercises.isEmpty, let round = done.cycleIndex {
                return LighterAsk(day: date, mesocycleId: run.mesocycle.id, round: round, templateId: done.dayPlan.id)
            }
            return MesocycleSchedule.progress(of: run, sessions: sessions, now: date).next.map { slot in
                LighterAsk(day: date, mesocycleId: run.mesocycle.id, round: slot.cycleIndex + 1, templateId: slot.dayPlan.id)
            }
        }
    }
}
