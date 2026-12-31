//
//  CircleWeek.swift
//  Compound
//
//  The circle's week: each person's goal and how far along they are.
//  Pure functions of users, sessions and a date, so all of it is tested without a manager.
//

import Foundation

enum CircleWeek {

    static let defaultGoal = 3
    static let goalRange = 1...7

    /// The user's weekly target, 3 when they have not picked one, clamped to 1–7 whatever the
    /// document holds.
    static func goal(for user: UserModel) -> Int {
        min(max(user.weeklySessionGoal ?? defaultGoal, goalRange.lowerBound), goalRange.upperBound)
    }

    /// How full the ring is: 0 to 1, never past full however far over goal someone goes.
    static func progress(sessions: Int, goal: Int) -> Double {
        guard goal > 0 else { return 1 }
        return min(max(Double(sessions) / Double(goal), 0), 1)
    }

    static func remaining(sessions: Int, goal: Int) -> Int {
        max(goal - sessions, 0)
    }

    /// Counted through `WorkoutSessionHighlights`, the same rule as the feed's weekly number.
    static func sessionCount(
        of userId: String,
        inWeekOf date: Date,
        sessions: [WorkoutSessionModel],
        calendar: Calendar = .current
    ) -> Int {
        WorkoutSessionHighlights.sessions(of: userId, inWeekOf: date, history: sessions, calendar: calendar).count
    }

    /// Completed working-set weight × reps across the user's sessions that week. External load only: this device knows no one else's bodyweight, so a pull-up
    /// adds nothing here for anyone (`MethodInfo.tonnage`).
    static func volumeKg(
        of userId: String,
        inWeekOf date: Date,
        sessions: [WorkoutSessionModel],
        calendar: Calendar = .current
    ) -> Double {
        WorkoutSessionHighlights.sessions(of: userId, inWeekOf: date, history: sessions, calendar: calendar)
            .flatMap(\.exercises)
            .flatMap(\.sets)
            .filter { !$0.isWarmup && $0.completedAt != nil }
            .reduce(0) { $0 + ($1.volumeKg ?? 0) }
    }
}
