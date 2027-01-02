//
//  WeeklyStreak.swift
//  Compound
//
//  The app's one streak: consecutive weeks in which the user finished at least their weekly
//  session goal. A rest day never breaks it, which a day streak did to anyone not training daily, and
//  neither does a week with nothing in it: only a week begun and left short does, and only once there is
//  no spare week left to fill it. A short week with a day of a break in it changes nothing. `maths/src/weeklyStreak.ts` is the reference.
//  Counted through `WorkoutSessionHighlights`' rule, like the circle's weekly goal, so the two
//  cannot disagree about what a session is.
//

import Foundation

struct WeeklyStreak: Equatable {

    /// Every fourth met week in a row earns a spare week.
    static let weeksPerSpare = 4
    /// The most spare weeks held at once.
    static let mostSpares = 2

    enum State: Equatable {
        /// This week's goal is met.
        case met
        /// Not met yet, with enough days left to meet it comfortably.
        case onTrack
        /// A streak to lose, a week begun, nothing logged today, and every day left is needed: the sessions
        /// still owed are at least the days left in the week, today included.
        case atRisk
        /// No streak and nothing logged this week.
        case none
    }

    /// Weeks the goal was met since the last short week with no spare to fill it, this week included once it
    /// is met. A week still under way does not break it, and an empty or filled one neither counts nor breaks it.
    let weeks: Int
    let best: Int
    let sessionsThisWeek: Int
    let goal: Int
    /// Days left in the week, today included.
    let daysRemaining: Int
    let trainedToday: Bool
    /// The instant this week ends, and the latest counted session's start: what the server's
    /// reminder needs to judge "at risk" on its own clock.
    let weekEndsAt: Date
    let lastTrainedAt: Date?
    /// Spare weeks held: one for every `weeksPerSpare` met weeks in a row, `mostSpares` at most.
    var spares = 0
    /// The first instants of the short weeks a spare filled, oldest first.
    var filledWeeks: [Date] = []
    /// This week met the goal and earned a spare.
    var earnedSpare = false
    /// Met weeks still to go until the next spare. Nil while as many are held as can be.
    var weeksToNextSpare: Int? = weeksPerSpare
    /// The run that last week ended by coming up short with no spare. 0 when it ended none.
    var endedLastWeek = 0
    /// A break has a day in this week, so it can't end the run.
    var isBreakWeek = false

    var sessionsRemaining: Int { CircleWeek.remaining(sessions: sessionsThisWeek, goal: goal) }

    var state: State {
        if sessionsThisWeek >= goal { return .met }
        if weeks > 0, sessionsThisWeek > 0, !trainedToday, !isBreakWeek, sessionsRemaining >= daysRemaining { return .atRisk }
        if weeks == 0, sessionsThisWeek == 0 { return .none }
        return .onTrack
    }

    /// `goal` is applied to every past week: the app keeps no history of goal changes, so a week
    /// is judged by today's goal.
    static func make(
        sessions: [WorkoutSessionModel],
        userId: String,
        goal: Int,
        breaks: [TrainingBreak] = [],
        now: Date = Date(),
        calendar: Calendar = .current
    ) -> WeeklyStreak {
        func weekStart(_ date: Date) -> Date {
            calendar.dateInterval(of: .weekOfYear, for: date)?.start ?? calendar.startOfDay(for: date)
        }

        let counted = sessions.filter {
            $0.authorId == userId && $0.endedAt != nil && !$0.isRestDay && $0.deletedAt == nil && $0.dateCreated <= now
        }
        let perWeek = Dictionary(grouping: counted) { weekStart($0.dateCreated) }.mapValues(\.count)

        func isAway(_ week: Date) -> Bool {
            guard let week = calendar.dateInterval(of: .weekOfYear, for: week) else { return false }
            return breaks.contains { $0.touches(week) }
        }

        let thisWeek = weekStart(now)
        // A short week spent away is left out, like an empty one.
        let read = perWeek.filter { $0.value >= goal || !isAway($0.key) }
        let run = Run(perWeek: read, goal: goal, thisWeek: thisWeek, lastWeek: weekStart(thisWeek.addingTimeInterval(-1)))

        let today = calendar.startOfDay(for: now)
        let weekEnd = calendar.dateInterval(of: .weekOfYear, for: now)?.end ?? today.addingTimeInterval(86_400)
        return WeeklyStreak(
            weeks: run.weeks,
            best: run.best,
            sessionsThisWeek: perWeek[thisWeek] ?? 0,
            goal: goal,
            daysRemaining: max(calendar.dateComponents([.day], from: today, to: weekEnd).day ?? 1, 1),
            trainedToday: counted.contains { calendar.isDate($0.dateCreated, inSameDayAs: now) },
            weekEndsAt: weekEnd,
            lastTrainedAt: counted.map(\.dateCreated).max(),
            spares: run.spares,
            filledWeeks: run.filledWeeks,
            earnedSpare: run.earnedSpare,
            weeksToNextSpare: run.spares < mostSpares ? weeksPerSpare - run.weeks % weeksPerSpare : nil,
            endedLastWeek: run.endedLastWeek,
            isBreakWeek: isAway(thisWeek)
        )
    }

    /// The weeks with a session in them, read in order. An empty one isn't among them, so it changes nothing
    /// and uses no spare.
    private struct Run {
        var weeks = 0
        var best = 0
        var spares = 0
        var earnedSpare = false
        var endedLastWeek = 0
        var filledWeeks: [Date] = []

        init(perWeek: [Date: Int], goal: Int, thisWeek: Date, lastWeek: Date) {
            for (week, count) in perWeek.sorted(by: { $0.key < $1.key }) {
                if count >= goal {
                    weeks += 1
                    let earns = weeks.isMultiple(of: weeksPerSpare) && spares < mostSpares
                    if earns { spares += 1 }
                    if week == thisWeek { earnedSpare = earns }
                } else if week < thisWeek {
                    fallShort(in: week, isLastWeek: week == lastWeek)
                }
                best = max(best, weeks)
            }
        }

        private mutating func fallShort(in week: Date, isLastWeek: Bool) {
            if spares > 0 {
                spares -= 1
                filledWeeks.append(week)
            } else {
                if isLastWeek { endedLastWeek = weeks }
                weeks = 0
            }
        }
    }
}

extension PrivateUserSettings {
    /// These settings with `streak`'s figures, as `streakReminder` in `functions/` reads them.
    func recording(_ streak: WeeklyStreak) -> PrivateUserSettings {
        var copy = self
        copy.weekStreak = streak.weeks
        copy.weekSessions = streak.sessionsThisWeek
        copy.weekGoal = streak.goal
        copy.weekEndsAt = streak.weekEndsAt
        copy.lastTrainedAt = streak.lastTrainedAt
        copy.weekSpares = streak.spares
        return copy
    }
}

/// Keeps the server's copy of the streak current: after each finish and on every launch, writing
/// only when something changed.
@MainActor
func recordWeeklyStreak(_ streak: WeeklyStreak, users: UserManager) async throws {
    guard users.privateSettings.recording(streak) != users.privateSettings else { return }
    try await users.updatePrivateSettings { $0 = $0.recording(streak) }
}

extension CoreInteractor {
    /// The signed-in user's streak, from their own sessions and their weekly goal. It goes through every
    /// session there is, and one card asks for it several times, so it is kept (`Remembered`).
    var weeklyStreak: WeeklyStreak {
        remembered.streak.value(on: Date()) {
            WeeklyStreak.make(
                sessions: workoutSessions,
                userId: currentUser?.userId ?? "",
                goal: currentUser.map(CircleWeek.goal(for:)) ?? CircleWeek.defaultGoal,
                breaks: trainingBreaks
            )
        }
    }

    /// Best-effort: a failed write leaves the reminder working from the last figures.
    func recordWeeklyStreak() async {
        guard currentUser != nil else { return }
        try? await Compound.recordWeeklyStreak(weeklyStreak, users: userManager)
    }
}
