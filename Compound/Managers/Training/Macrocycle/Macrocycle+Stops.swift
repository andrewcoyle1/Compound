//
//  Macrocycle+Stops.swift
//  Compound
//
//  A plan left before its block is done: put away with its place kept, passed over for the next block, made
//  easy for a round, or opened again because the workout that finished it was deleted. Pure.
//

import Foundation

/// A plan that was put away with workouts still open in it.
struct PausedPlan {
    let macrocycle: Macrocycle
    let mesocycle: Mesocycle
    /// The 1-based round it waits at.
    let round: Int
    /// Workouts done in the block.
    let done: Int

    /// The last plan put away, while nothing is followed and it still has something open.
    init?(macrocycles: [Macrocycle], mesocycles: [Mesocycle], sessions: [WorkoutSessionModel], now: Date = Date()) {
        guard !macrocycles.contains(where: { $0.status == .active || $0.status == .completed }),
              let plan = macrocycles.filter({ $0.status == .ended }).max(by: { $0.dateModified < $1.dateModified }),
              let mesocycle = mesocycles.first(where: { $0.id == plan.currentMesocycleId }) else { return nil }
        let progress = MesocycleSchedule.progress(of: plan.run(of: mesocycle), sessions: sessions, now: now)
        let done = progress.cycles.joined().count { !$0.isRest && $0.completedSessionId != nil }
        guard let next = progress.next, done > 0 else { return nil }
        macrocycle = plan
        self.mesocycle = mesocycle
        round = next.cycleIndex + 1
        self.done = done
    }
}

/// A block that counted as done until one of its workouts was deleted, after the plan had moved on.
struct UndoneBlock {
    let macrocycle: Macrocycle
    let mesocycle: Mesocycle
    let block: FinishedBlock
    /// The workout that is open again.
    let open: MesocycleSchedule.Slot
    /// The block that was begun since, and how many of its workouts are done.
    let since: Mesocycle?
    let sinceDone: Int

    init?(macrocycle: Macrocycle?, mesocycles: [Mesocycle], sessions: [WorkoutSessionModel], now: Date = Date()) {
        guard let plan = macrocycle, plan.status == .active, plan.mesocycleIndex > 0 else { return nil }
        let before = plan.mesocycleIndex - 1
        guard plan.mesocycleIds.indices.contains(before),
              let block = plan.blocksThisTime.last(where: { $0.mesocycleId == plan.mesocycleIds[before] }), !block.isEasyRound,
              let mesocycle = mesocycles.first(where: { $0.id == block.mesocycleId }) else { return nil }
        // Counted again, so that a block edited since isn't taken for one with a workout missing.
        let left = sessions.count {
            $0.mesocycleId == block.mesocycleId && $0.isFinishedWorkout
                && ($0.endedAt ?? $0.dateCreated) >= block.startedAt && ($0.endedAt ?? $0.dateCreated) <= block.endedAt
        }
        guard left < block.done, let open = MesocycleSchedule.progress(
            of: plan.reopening(block).run(of: mesocycle), sessions: sessions, now: now
        ).next else { return nil }
        self.macrocycle = plan
        self.mesocycle = mesocycle
        self.block = block
        self.open = open
        since = mesocycles.first { $0.id == plan.currentMesocycleId }
        sinceDone = sessions.count {
            $0.mesocycleId == plan.currentMesocycleId && $0.isFinishedWorkout && ($0.endedAt ?? $0.dateCreated) >= plan.mesocycleStartedAt
        }
    }
}

extension Macrocycle {

    /// Its current block, as the schedule follows it.
    func run(of mesocycle: Mesocycle) -> MesocycleSchedule.Run {
        MesocycleSchedule.Run(
            mesocycle: mesocycle, startedAt: mesocycleStartedAt, skips: currentSkips, firstMicrocycleIndex: startMicrocycleIndex ?? 0
        )
    }

    /// Followed again from where it was put away. What was done before still counts.
    func carriedOn(now: Date = Date()) -> Macrocycle {
        var plan = self
        plan.status = .active
        plan.dateModified = now
        return plan
    }

    /// Every workout still open in the block, skipped: the block is over as it stands.
    func skippingTheRest(of mesocycle: Mesocycle, sessions: [WorkoutSessionModel], now: Date = Date()) -> Macrocycle {
        var plan = self
        let open = MesocycleSchedule.progress(of: run(of: mesocycle), sessions: sessions, now: now).cycles.joined().filter(\.isOpenWorkout)
        plan.skips += open.map {
            CycleSkip(mesocycleIndex: mesocycleIndex, cycleIndex: $0.cycleIndex, position: $0.position, templateId: $0.dayPlan.id, date: now)
        }
        plan.dateModified = now
        return plan
    }

    /// Back to the block before this one, which has a workout open again.
    func reopening(_ block: FinishedBlock, now: Date = Date()) -> Macrocycle {
        var plan = self
        let early = block.rounds.prefix { $0.planned == 0 }.count
        plan.mesocycleIndex = max(mesocycleIndex - 1, 0)
        plan.mesocycleStartedAt = block.startedAt
        plan.startMicrocycleIndex = early > 0 ? early : nil
        plan.finishedBlocks?.removeAll { $0.id == block.id }
        plan.dateModified = now
        return plan
    }
}

extension Mesocycle {

    /// The 1-based `round` with about half its sets, and the rounds after it as they were.
    func easing(round: Int) -> Mesocycle {
        var plan = self
        for day in plan.workoutTemplates.indices {
            for place in plan.workoutTemplates[day].exercises.indices {
                var exercise = plan.workoutTemplates[day].exercises[place]
                let usual = exercise.setTargets(forMicrocycle: round)
                guard !usual.isEmpty else { continue }
                var rounds = exercise.setTargetsByMicrocycle.filter { $0.fromMicrocycle != round }
                if round < numMicrocycles, !rounds.contains(where: { $0.fromMicrocycle == round + 1 }) {
                    rounds.append(MicrocycleSetTargets(fromMicrocycle: round + 1, setTargets: usual))
                }
                rounds.append(MicrocycleSetTargets(
                    fromMicrocycle: round, setTargets: Array(usual.prefix(MesocycleDeload.setCount(from: usual.count)))
                ))
                exercise.setTargetsByMicrocycle = rounds.sorted { $0.fromMicrocycle < $1.fromMicrocycle }
                plan.workoutTemplates[day].exercises[place] = exercise
            }
        }
        return plan
    }
}
