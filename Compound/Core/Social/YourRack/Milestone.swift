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
