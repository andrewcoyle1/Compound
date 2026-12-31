//
//  FinishedBlock.swift
//  Compound
//
//  A block of a plan as it was when it ended: its rounds, and what was done in each. Kept with the plan,
//  because the mesocycle itself may be edited or done again later.
//

import Foundation

/// One round of a finished block.
struct FinishedRound: Codable, Sendable, Hashable {
    /// Workouts asked for, done and skipped. None are asked for in a round from before the person joined.
    let planned: Int
    let done: Int
    let skipped: Int
    /// Sets logged in the workouts done.
    let sets: Int

    enum CodingKeys: String, CodingKey {
        case planned
        case done
        case skipped
        case sets
    }
}

struct FinishedBlock: Codable, Sendable, Hashable, Identifiable {
    let mesocycleId: String
    let name: String
    /// Which time through the plan it was, from 1.
    let iteration: Int
    let startedAt: Date
    let endedAt: Date
    let rounds: [FinishedRound]

    enum CodingKeys: String, CodingKey {
        case mesocycleId = "mesocycle_id"
        case name
        case iteration
        case startedAt = "started_at"
        case endedAt = "ended_at"
        case rounds
    }

    /// The same block done again starts at another time.
    var id: String { "\(mesocycleId)-\(Int(startedAt.timeIntervalSince1970))" }

    var planned: Int { rounds.reduce(0) { $0 + $1.planned } }
    var done: Int { rounds.reduce(0) { $0 + $1.done } }
    var skipped: Int { rounds.reduce(0) { $0 + $1.skipped } }

    /// The 1-based rounds with none of their workouts done.
    var missedRounds: [Int] {
        rounds.indices.filter { rounds[$0].planned > 0 && rounds[$0].done == 0 }.map { $0 + 1 }
    }

    /// Under half of the workouts done is too few to say what changed. Compound's own choice.
    var isTooFewToTell: Bool { done * 2 < planned }

    var isEasyRound: Bool { Mesocycle.isEasyRound(mesocycleId) }
}

extension FinishedBlock {
    /// The block `run` has come to, or nil while a workout in it is still open or it has none at all.
    init?(
        run: MesocycleSchedule.Run,
        iteration: Int,
        sessions: [WorkoutSessionModel],
        now: Date = Date()
    ) {
        let progress = MesocycleSchedule.progress(of: run, sessions: sessions, now: now)
        guard progress.isMesocycleComplete else { return nil }
        let sets = Dictionary(sessions.map { ($0.id, $0.loggedSetCount) }, uniquingKeysWith: { first, _ in first })
        let rounds = progress.cycles.map { slots in
            let workouts = slots.filter { !$0.isRest && $0.state != .beforeStart }
            return FinishedRound(
                planned: workouts.count,
                done: workouts.count { $0.completedSessionId != nil },
                skipped: workouts.count { $0.state == .skipped },
                sets: workouts.compactMap(\.completedSessionId).reduce(0) { $0 + (sets[$1] ?? 0) }
            )
        }
        guard rounds.contains(where: { $0.planned > 0 }) else { return nil }
        let lastDone = progress.cycles.joined().filter { !$0.isRest }.compactMap(\.completedAt).max()
        let lastEnd = [lastDone, run.skips.map(\.date).max()].compactMap { $0 }.max()
        self.init(
            mesocycleId: run.mesocycle.id,
            name: run.mesocycle.name,
            iteration: iteration,
            startedAt: run.startedAt,
            endedAt: lastEnd ?? now,
            rounds: rounds
        )
    }
}
