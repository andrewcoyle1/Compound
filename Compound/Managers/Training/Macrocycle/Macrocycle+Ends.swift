//
//  Macrocycle+Ends.swift
//  Compound
//
//  What a plan becomes when one of its blocks is done and the person picks what comes next. Nothing here
//  happens by itself: a finished block waits until one of these is chosen.
//

import Foundation

extension Macrocycle {

    /// The blocks finished this time through the plan, oldest first.
    var blocksThisTime: [FinishedBlock] {
        (finishedBlocks ?? []).filter { $0.iteration == iteration }.sorted { $0.endedAt < $1.endedAt }
    }

    /// `block` kept with the plan, in place of what was kept of it before.
    func keeping(_ block: FinishedBlock) -> Macrocycle {
        var plan = self
        plan.finishedBlocks = (finishedBlocks ?? []).filter { $0.id != block.id } + [block]
        return plan
    }

    /// The mesocycle at `index`, from its first round. An easy round is done once: it leaves the plan.
    func goingOn(to index: Int, now: Date = Date()) -> Macrocycle {
        var plan = self
        plan.mesocycleIndex = index
        if let current = currentMesocycleId, Mesocycle.isEasyRound(current), index > mesocycleIndex {
            plan.mesocycleIds.remove(at: mesocycleIndex)
            plan.mesocycleIndex -= 1
        }
        return plan.fromFirstRound(now: now)
    }

    /// The block just done, once more. The rest of the plan stays as it is.
    func doingAgain(now: Date = Date()) -> Macrocycle {
        fromFirstRound(now: now)
    }

    /// An easy round between the block just done and the next.
    func withEasyRound(_ easyId: String, now: Date = Date()) -> Macrocycle {
        var plan = self
        plan.mesocycleIndex = min(mesocycleIndex + 1, mesocycleIds.count)
        plan.mesocycleIds.insert(easyId, at: plan.mesocycleIndex)
        return plan.fromFirstRound(now: now)
    }

    /// The skipped workouts of a 1-based round, to do after all.
    func reopening(round: Int, now: Date = Date()) -> Macrocycle {
        var plan = self
        plan.skips.removeAll { $0.mesocycleIndex == mesocycleIndex && $0.cycleIndex == round - 1 }
        // The block isn't done after all.
        plan.finishedBlocks?.removeAll { $0.mesocycleId == currentMesocycleId && $0.startedAt == mesocycleStartedAt }
        plan.status = .active
        plan.dateModified = now
        return plan
    }

    /// Put away: nothing is scheduled until another is picked.
    func stopped(now: Date = Date()) -> Macrocycle {
        var plan = self
        plan.status = .ended
        plan.dateModified = now
        return plan
    }

    private func fromFirstRound(now: Date) -> Macrocycle {
        var plan = self
        plan.status = .active
        plan.mesocycleStartedAt = now
        plan.startMicrocycleIndex = nil
        plan.skips.removeAll { $0.mesocycleIndex >= plan.mesocycleIndex }
        plan.dateModified = now
        return plan
    }
}

// MARK: - The easy round

extension Mesocycle {

    private static let easyPrefix = "easy-round-"

    static func isEasyRound(_ id: String) -> Bool { id.hasPrefix(easyPrefix) }

    /// One round of the block just done, as a deload week is trained (`MesocycleDeload`): about half the sets,
    /// a little lighter. It takes the targets of the last round that wasn't already an easy one.
    func easyRound(now: Date = Date()) -> Mesocycle {
        let rounds = max(numMicrocycles, 1)
        let round = MesocycleSchedule.isDeload(cycleIndex: rounds, of: self) ? max(rounds - 1, 1) : rounds
        return Mesocycle(
            id: Self.easyPrefix + id,
            authorId: authorId,
            name: String(localized: "Easy Round"),
            icon: icon,
            colour: colour,
            numMicrocycles: 1,
            deload: .end,
            workoutTemplates: workoutTemplates.map { day in
                var day = day.asTrained(inRound: round)
                for index in day.exercises.indices { day.exercises[index].setTargetsByMicrocycle = [] }
                return day
            },
            dateCreated: now,
            dateModified: now
        )
    }
}
