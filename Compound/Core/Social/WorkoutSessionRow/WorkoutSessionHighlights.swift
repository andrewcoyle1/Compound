//
//  WorkoutSessionHighlights.swift
//  Compound
//

import Foundation

/// What made a finished session worth a reaction, read off the author's own history: the lifts
/// that beat everything they had done before, and where the session falls in its week.
///
/// Pure functions of the session and the sessions it is compared with, so the feed card can be
/// tested without any manager behind it.
enum WorkoutSessionHighlights {

    struct PersonalRecord: Equatable {
        let exerciseName: String
        /// The record itself, e.g. "100 kg × 5", "20 reps", "1:30", "5.2 km".
        let detail: String
    }

    /// The exercises in `session` whose best working set beat the author's best for that exercise
    /// across every finished session dated before it.
    ///
    /// A first-ever lift is not a record: with nothing earlier to beat, nothing is flagged —
    /// otherwise someone's first logged workout would be a wall of "PR" badges.
    static func personalRecords(
        in session: WorkoutSessionModel,
        priorSessions: [WorkoutSessionModel],
        limit: Int = 3
    ) -> [PersonalRecord] {
        let earlier = priorSessions.filter {
            counts($0, author: session.authorId) && $0.id != session.id && $0.dateCreated < session.dateCreated
        }
        var seen = Set<String>()
        var records: [PersonalRecord] = []

        for exercise in session.exercises where seen.insert(exercise.templateId).inserted {
            guard records.count < limit,
                  let now = best(exercise.templateId, mode: exercise.trackingMode, in: [session]),
                  let before = best(exercise.templateId, mode: exercise.trackingMode, in: earlier),
                  (now.value, now.reps) > (before.value, before.reps)
            else { continue }
            let unit = exercise.loggedWorkingSets.lazy.compactMap(\.weightUnit).first ?? exercise.weightUnit ?? session.authorWeightUnit
            // Beaten on the total; described as the set reads, without a machine base kept out of it.
            records.append(PersonalRecord(exerciseName: exercise.name, detail: describe((now.value, now.reps), mode: exercise.trackingMode, unit: unit)))
        }
        return records
    }

    /// How far `setId` beat everything done before it, in words: "up 2.5 kg". Nil when it didn't, and nil the first
    /// time an exercise is done. `session` is still running. A later set has to beat this one as well, so three equal
    /// sets are one record.
    static func record(of setId: String, in exercise: WorkoutExerciseModel, session: WorkoutSessionModel, priorSessions: [WorkoutSessionModel]) -> String? {
        let templateId = exercise.templateId
        let earlier = priorSessions.filter { prior in
            counts(prior, author: session.authorId) && prior.id != session.id && prior.dateCreated < session.dateCreated
                && prior.exercises.contains { $0.templateId == templateId }
        }
        var ended = session
        ended.endSession(at: session.endedAt ?? Date())
        var without = ended
        without.exercises = ended.exercises.map { exercise in
            var exercise = exercise
            exercise.sets.removeAll { $0.id == setId }
            return exercise
        }
        let mode = exercise.trackingMode
        guard let now = best(templateId, mode: mode, in: [ended]),
              let before = best(templateId, mode: mode, in: earlier) else { return nil }
        let toBeat = [before, best(templateId, mode: mode, in: [without])].compactMap { $0 }.max { ($0.value, $0.reps) < ($1.value, $1.reps) } ?? before
        guard (now.value, now.reps) > (toBeat.value, toBeat.reps) else { return nil }
        let unit = exercise.loggedWorkingSets.lazy.compactMap(\.weightUnit).first ?? exercise.weightUnit ?? session.authorWeightUnit
        return gain(from: before, to: now, mode: mode, unit: unit)
    }

    private static func gain(from before: Mark, to now: Mark, mode: TrackingMode, unit: ExerciseWeightUnit) -> String {
        let more = now.value - before.value
        switch mode {
        case .weightReps where more <= 0: return String(localized: "Best yet, \(now.reps - before.reps) more reps")
        case .weightReps: return String(localized: "Best yet, up \(Format.weight(kg: more, unit: unit))")
        case .repsOnly: return String(localized: "Best yet, \(Int(more)) more reps")
        case .timeOnly, .distanceTime: return String(localized: "Best yet, up \(describe((more, 0), mode: mode, unit: unit))")
        }
    }

    /// Where `session` falls among the author's finished, non-rest sessions in its calendar week:
    /// 1 for the first, 3 for the third. Later sessions that week do not change it.
    static func weeklyWorkoutNumber(
        of session: WorkoutSessionModel,
        history: [WorkoutSessionModel],
        calendar: Calendar = .current
    ) -> Int {
        let earlierThisWeek = sessions(of: session.authorId, inWeekOf: session.dateCreated, history: history, calendar: calendar)
            .filter { $0.id != session.id && $0.dateCreated <= session.dateCreated }
        return earlierThisWeek.count + 1
    }

    /// "3rd workout of the week", from the second one on — a first is not news. "Of the week"
    /// rather than "this week", because the card can be read long after the week is over.
    static func weeklyWorkoutText(_ number: Int) -> String? {
        guard number >= 2 else { return nil }
        let formatter = NumberFormatter()
        formatter.numberStyle = .ordinal
        let ordinal = formatter.string(from: NSNumber(value: number)) ?? "\(number)"
        return String(localized: "\(String(describing: ordinal)) workout of the week")
    }

    /// "6-week streak", the `WeeklyStreak` stamped on the session when the author finished it. Only
    /// from two weeks on, like the weekly count; absent on sessions finished before weekly streaks.
    static func streakText(_ weeks: Int?) -> String? {
        guard let weeks, weeks > 1 else { return nil }
        return String(localized: "\(weeks)-week streak")
    }

    /// `author`'s finished, non-rest sessions dated in the calendar week containing `date`. The one
    /// weekly bucketing rule: the feed's "3rd workout this week" and the circle's weekly goal both
    /// count through here, so they cannot disagree.
    static func sessions(
        of author: String,
        inWeekOf date: Date,
        history: [WorkoutSessionModel],
        calendar: Calendar = .current
    ) -> [WorkoutSessionModel] {
        let week = calendar.weekRange(of: date)
        return history.filter { week.contains($0.dateCreated) && counts($0, author: author) }
    }

    // MARK: - Helpers

    private static func counts(_ session: WorkoutSessionModel, author: String) -> Bool {
        session.authorId == author && session.endedAt != nil && !session.isRestDay && session.deletedAt == nil
    }

    /// A best set, compared on `value` then `reps`.
    struct Mark {
        let value: Double
        let reps: Int
    }

    /// The best completed working set of one exercise across `sessions`, as a pair compared
    /// value first, then reps. Weighted lifts reuse the exercise detail screen's heaviest-set rule
    /// (weight, then reps at that weight); every other mode takes the largest reps, time or distance.
    static func best(_ templateId: String, mode: TrackingMode, in sessions: [WorkoutSessionModel]) -> Mark? {
        if mode == .weightReps {
            let stats = ExerciseModelDetailStats.make(from: sessions, templateId: templateId)
            return stats.heaviestSetKg > 0 ? Mark(value: stats.heaviestSetKg, reps: stats.repsAtHeaviestSet) : nil
        }
        let values = sessions
            .filter { $0.endedAt != nil }
            .flatMap(\.exercises)
            .filter { $0.templateId == templateId }
            .flatMap(\.workingSets)
            .filter { $0.completedAt != nil }
            .compactMap { set -> Double? in
                switch mode {
                case .repsOnly: set.reps.map(Double.init)
                case .timeOnly: set.durationSec.map(Double.init)
                case .distanceTime: set.distanceMeters
                case .weightReps: nil
                }
            }
        guard let top = values.max(), top > 0 else { return nil }
        return Mark(value: top, reps: 0)
    }

    /// A weighted record in the unit the author lifted it in (`WorkoutSetModel.weightUnit`).
    static func describe(_ mark: (value: Double, reps: Int), mode: TrackingMode, unit: ExerciseWeightUnit) -> String {
        switch mode {
        case .weightReps:
            return "\(Format.weight(kg: mark.value, unit: unit)) × \(mark.reps)"
        case .repsOnly:
            return Format.reps(Int(mark.value))
        case .timeOnly:
            return Duration.seconds(mark.value).formatted(.time(pattern: .minuteSecond))
        case .distanceTime:
            return mark.value >= 1000
                ? "\((mark.value / 1000).formatted(.number.precision(.fractionLength(0...1)))) km"
                : "\(Int(mark.value)) m"
        }
    }
}
