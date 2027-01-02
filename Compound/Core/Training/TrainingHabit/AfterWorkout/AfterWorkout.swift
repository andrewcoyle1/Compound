//
//  AfterWorkout.swift
//  Compound
//

import Foundation

/// What a finished workout did to the week: its plate on the bar, and the week, the spare and the milestone it
/// may have brought with it. Worked out from the workouts themselves, so nothing here is stored.
struct AfterWorkout: Equatable {

    enum Step: Equatable {
        case bar, week, spare
        case milestone(Milestone)
    }

    let session: WorkoutSessionModel
    let streak: WeeklyStreak
    let plates: [WeekPlateBar.Plate]
    /// "who trains 3 times a week", where they said so.
    let identity: String?
    let steps: [Step]

    var isShort: Bool { session.isShort == true }
    var isWeekDone: Bool { streak.sessionsThisWeek >= streak.goal }

    /// It is the one that got to the goal. A fourth of three is one more plate.
    var fillsWeek: Bool { steps.contains(.week) }

    /// Nil for a workout that isn't this week's: there is no bar to put it on.
    init?(
        session: WorkoutSessionModel, sessions: [WorkoutSessionModel], goal: Int, identity: String?,
        breaks: [TrainingBreak] = [], now: Date = Date(), calendar: Calendar = .current
    ) {
        guard session.isFinishedWorkout,
              calendar.isDate(session.dateCreated, equalTo: now, toGranularity: .weekOfYear) else { return nil }
        let userId = session.authorId
        // It may still be on its way into the saved ones.
        let others = sessions.filter { $0.id != session.id && $0.authorId == userId }
        let streak = WeeklyStreak.make(sessions: others + [session], userId: userId, goal: goal, breaks: breaks, now: now, calendar: calendar)
        let before = WeeklyStreak.make(sessions: others, userId: userId, goal: goal, breaks: breaks, now: now, calendar: calendar)
        self.session = session
        self.streak = streak
        self.identity = identity
        plates = WeekPlateBar.Plate.plates(of: others + [session], inWeekOf: now, new: session.id, calendar: calendar)
        var steps = [Step.bar]
        // Only the workout that gets to the goal: a fourth of three is one more plate.
        if streak.sessionsThisWeek >= goal, before.sessionsThisWeek < goal {
            steps.append(.week)
            if streak.earnedSpare { steps.append(.spare) }
            if Milestone.Kind.weeks.steps.contains(streak.weeks) {
                steps.append(.milestone(Milestone(kind: .weeks, count: streak.weeks, isEarned: true)))
            }
        }
        self.steps = steps
    }
}
