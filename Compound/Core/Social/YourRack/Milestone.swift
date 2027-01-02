//
//  Milestone.swift
//  Compound
//

import Foundation

/// A weight plate for something done often enough. Nothing is stored: each is worked out from the workouts
/// themselves, so deleting one can take a plate back. There is none for losing weight, on purpose:
/// the parts of the way to a goal weight (`GoalPart`) go by, and aren't kept.
struct Milestone: Identifiable, Equatable {
    enum Kind: String, CaseIterable {
        case workouts, weeks

        /// Where the plates are: Compound's own choice.
        var steps: [Int] {
            switch self {
            case .workouts: [1, 10, 25, 50, 100, 200, 300, 500, 1_000]
            case .weeks: [4, 10, 26, 52, 104]
            }
        }
    }

    let kind: Kind
    let count: Int
    let isEarned: Bool

    var id: String { "\(kind.rawValue)-\(count)" }

    /// Every plate of a kind up to the next one to earn.
    static func rack(_ kind: Kind, done: Int) -> [Milestone] {
        let earned = kind.steps.filter { $0 <= done }
        let next = kind.steps.first { $0 > done }
        return (earned + [next].compactMap { $0 }).map { Milestone(kind: kind, count: $0, isEarned: $0 <= done) }
    }

    /// The plate a finished workout earned, if it was one of the round numbers.
    static func earned(by session: WorkoutSessionModel, in sessions: [WorkoutSessionModel]) -> Milestone? {
        guard session.isFinishedWorkout else { return nil }
        let others = sessions.filter {
            $0.id != session.id && $0.authorId == session.authorId && $0.isFinishedWorkout && $0.dateCreated <= session.dateCreated
        }
        let count = others.count + 1
        guard Kind.workouts.steps.contains(count) else { return nil }
        return Milestone(kind: .workouts, count: count, isEarned: true)
    }

    var title: String {
        switch (kind, count) {
        case (.workouts, 1): String(localized: "Your first workout")
        case (.workouts, _): String(localized: "\(count) workouts")
        case (.weeks, _): String(localized: "\(count) weeks in a row")
        }
    }

    /// The word pressed into the plate.
    var word: String {
        switch (kind, count) {
        case (.workouts, 1): String(localized: "WORKOUT", comment: "On a weight plate, under the number 1")
        case (.workouts, _): String(localized: "WORKOUTS", comment: "On a weight plate, under a number")
        case (.weeks, _): String(localized: "WEEKS", comment: "On a weight plate, under a number")
        }
    }
}

/// A plate on someone's own bar: the day and the workout that earned it, or how far off it is.
struct ProfilePlate: Identifiable, Equatable {
    let milestone: Milestone
    /// Nil until it is earned.
    var day: Date?
    var workoutName: String?
    var left = 1

    var id: String { milestone.id }

    /// Every plate earned, in the order they came, then the next of each kind. `streak` is the run under way, which the
    /// next plate for weeks is counted from.
    static func bar(sessions: [WorkoutSessionModel], streak: Int) -> [ProfilePlate] {
        let sessions = sessions.sorted { $0.dateCreated < $1.dateCreated }
        let workouts = Milestone.rack(.workouts, done: sessions.count).map { milestone in
            let session = milestone.isEarned ? sessions[milestone.count - 1] : nil
            return ProfilePlate(
                milestone: milestone, day: session?.dateCreated, workoutName: session?.name, left: max(1, milestone.count - sessions.count)
            )
        }
        let best = sessions.compactMap(\.weekStreakCount).max() ?? 0
        let weeks = Milestone.rack(.weeks, done: best).map { milestone in
            let session = milestone.isEarned ? sessions.first { ($0.weekStreakCount ?? 0) >= milestone.count } : nil
            return ProfilePlate(milestone: milestone, day: session?.dateCreated, workoutName: session?.name, left: max(1, milestone.count - streak))
        }
        let all = workouts + weeks
        return all.filter(\.milestone.isEarned).sorted { ($0.day ?? .distantPast) < ($1.day ?? .distantPast) } + all.filter { !$0.milestone.isEarned }
    }

    /// "December 8, Leg Day", "In a row, on November 29", or "88 to go".
    func caption(now: Date = .now, calendar: Calendar = .current) -> String {
        guard milestone.isEarned, let day else {
            return milestone.kind == .workouts && milestone.count == 1 ? String(localized: "It takes one workout") : String(localized: "\(left) to go")
        }
        let isToday = calendar.isDate(day, inSameDayAs: now)
        switch milestone.kind {
        case .workouts:
            let words = isToday ? String(localized: "Today") : ProfileWords.date(day, now: now, calendar: calendar)
            return [words, workoutName].compactMap { $0 }.filter { !$0.isEmpty }.joined(separator: ", ")
        case .weeks:
            return isToday ? String(localized: "In a row, today") : String(localized: "In a row, on \(ProfileWords.date(day, now: now, calendar: calendar))")
        }
    }
}
