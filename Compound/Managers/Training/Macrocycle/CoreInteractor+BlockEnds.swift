//
//  CoreInteractor+BlockEnds.swift
//  Compound
//

import Foundation

/// A block that is done and waits for what comes next.
struct EndedBlock {
    let macrocycle: Macrocycle
    let mesocycle: Mesocycle
    let block: FinishedBlock
    /// The next mesocycle in the plan that still exists, and where it is.
    let next: Mesocycle?
    let nextIndex: Int?

    /// Every block of the plan is done.
    var isPlanDone: Bool { nextIndex == nil }

    /// The blocks of this time through the plan with this one last. An easy round is not a block.
    var blocks: [FinishedBlock] { macrocycle.keeping(block).blocksThisTime.filter { !$0.isEasyRound } }
}

extension EndedBlock {
    init?(macrocycle: Macrocycle?, run: MesocycleSchedule.Run?, mesocycles: [Mesocycle], sessions: [WorkoutSessionModel], now: Date = Date()) {
        guard let macrocycle, let run, macrocycle.currentMesocycleId == run.mesocycle.id,
              macrocycle.status == .active || macrocycle.status == .completed,
              let block = FinishedBlock(run: run, iteration: macrocycle.iteration, sessions: sessions, now: now) else { return nil }
        let following = macrocycle.mesocycleIds.indices.filter { $0 > macrocycle.mesocycleIndex }
        let nextIndex = following.first { index in mesocycles.contains { $0.id == macrocycle.mesocycleIds[index] } }
        self.init(
            macrocycle: macrocycle,
            mesocycle: run.mesocycle,
            block: block,
            next: nextIndex.flatMap { index in mesocycles.first { $0.id == macrocycle.mesocycleIds[index] } },
            nextIndex: nextIndex
        )
    }
}

/// What can come after a block.
enum BlockEndChoice: Hashable {
    /// The plan's next block.
    case next
    /// About half the sets, a little lighter, for one round.
    case easyRound
    /// The same block once more, inside its plan.
    case again
    /// The whole plan from its first block.
    case planAgain
    /// A round that was skipped.
    case missedRound(Int)
    /// Another plan, picked in the library.
    case somethingElse
    case noPlan
}

extension CoreInteractor {

    // MARK: - A block that is done

    var endedBlock: EndedBlock? {
        EndedBlock(macrocycle: currentMacrocycle, run: activeMesocycleRun, mesocycles: mesocycles, sessions: workoutSessions)
    }

    /// Every block done, in every plan, the latest first.
    var finishedBlocks: [FinishedBlock] {
        var blocks = macrocycles.flatMap { $0.finishedBlocks ?? [] }
        // The one waiting isn't kept with its plan until something comes after it.
        if let waiting = endedBlock?.block, !blocks.contains(where: { $0.id == waiting.id }) { blocks.append(waiting) }
        return blocks.filter { !$0.isEasyRound }.sorted { $0.endedAt > $1.endedAt }
    }

    /// Starts what was picked, and answers the plan as it now is. `somethingElse` starts nothing here.
    @discardableResult
    func startAfterBlock(_ choice: BlockEndChoice, now: Date = Date()) async throws -> Macrocycle? {
        guard let ended = endedBlock else { return nil }
        let plan = ended.macrocycle.keeping(ended.block)
        let moved: Macrocycle
        switch choice {
        case .next:
            guard let index = ended.nextIndex else { return nil }
            moved = plan.goingOn(to: index, now: now)
        case .easyRound:
            let easy = ended.mesocycle.easyRound(now: now)
            try await mesocycleManager.saveMesocycle(mesocycle: easy)
            moved = plan.withEasyRound(easy.id, now: now)
        case .again: moved = plan.doingAgain(now: now)
        case .planAgain: moved = plan.repeated(now: now)
        // The block isn't done after all, so nothing of it is kept yet.
        case .missedRound(let round): moved = ended.macrocycle.reopening(round: round, now: now)
        case .noPlan: moved = plan.stopped(now: now)
        case .somethingElse: return nil
        }
        try await follow(moved)
        await endPlanBreak()
        return moved
    }

    /// Undoes it: the plan goes back to the block that was done.
    func putBackMacrocycle(_ before: Macrocycle) async throws {
        var plan = before
        plan.dateModified = Date()
        try await follow(plan)
    }

    /// Another plan is about to take over: keeps the block that was waiting with its own plan.
    func keepWaitingBlock() async throws -> Macrocycle? {
        guard let ended = endedBlock else { return nil }
        let plan = ended.macrocycle.keeping(ended.block)
        try await macrocycleManager.save(plan)
        return plan
    }

    // MARK: - A plan left early

    var pausedPlan: PausedPlan? {
        PausedPlan(macrocycles: macrocycles, mesocycles: mesocycles, sessions: workoutSessions)
    }

    var undoneBlock: UndoneBlock? {
        UndoneBlock(macrocycle: currentMacrocycle, mesocycles: mesocycles, sessions: workoutSessions)
    }

    /// Puts the plan away with its place kept. An account from before plans gets one first, or there would
    /// be nothing to put away.
    func pausePlan() async throws {
        await migrateActiveMesocycleToMacrocycleIfNeeded()
        guard let plan = currentMacrocycle else { return }
        try await follow(plan.stopped())
    }

    func carryOn(_ paused: PausedPlan) async throws {
        try await follow(paused.macrocycle.carriedOn())
    }

    /// Ends the block as it stands and starts the plan's next.
    func passOverBlock() async throws {
        guard let plan = currentMacrocycle, let run = activeMesocycleRun else { return }
        let over = plan.skippingTheRest(of: run.mesocycle, sessions: workoutSessions)
        guard let ended = EndedBlock(macrocycle: over, run: over.run(of: run.mesocycle), mesocycles: mesocycles, sessions: workoutSessions),
              let next = ended.nextIndex else { return }
        try await follow(over.keeping(ended.block).goingOn(to: next))
    }

    func reopenBlock(_ undone: UndoneBlock) async throws {
        try await follow(undone.macrocycle.reopening(undone.block))
    }

    /// About half the sets for the round under way, written into the plan.
    func easeRound() async throws {
        guard let run = activeMesocycleRun,
              let next = MesocycleSchedule.progress(of: run, sessions: workoutSessions).next,
              let userId else { return }
        // The plan's page offers it back for thirty days.
        mesocycleManager.keepPlanVersion(PlanVersion(plan: run.mesocycle, replacedAt: Date()), planId: run.mesocycle.id, userId: userId)
        try await mesocycleManager.saveMesocycle(mesocycle: run.mesocycle.easing(round: next.cycleIndex + 1))
        refreshWidgetSnapshot()
    }

    private func follow(_ plan: Macrocycle) async throws {
        try await macrocycleManager.moveOn(plan)
        if plan.status == .active, let mesocycleId = plan.currentMesocycleId, mesocycleId != currentUser?.submittedActiveMesocycleId {
            try await userManager.updateActiveMesocycleId(mesocycleId: mesocycleId)
        }
        refreshWidgetSnapshot()
    }
}
