//
//  MacrocycleManagerTests.swift
//  CompoundUnitTests
//
//  A macrocycle runs its mesocycles in order: one that is done waits for the user to pick what comes
//  next, and the last marks the macrocycle complete. Someone joining part-way starts at the mesocycle and
//  microcycle they are on.
//

import Testing
import Foundation
@testable import Compound

@MainActor
struct MacrocycleManagerTests {

    private let start = Date(timeIntervalSince1970: 1_000_000)

    private func mesocycle(_ id: String, microcycles: Int = 1) -> Mesocycle {
        Mesocycle(
            id: id, authorId: "me", name: id, icon: "dumbbell", colour: "#FF0000", numMicrocycles: microcycles,
            workoutTemplates: [WorkoutTemplateModel(id: "\(id)-a", authorId: "me", name: "A", exercises: [WorkoutTemplateExercise(exercise: .mock, setRestTimers: false)])],
            dateCreated: start
        )
    }

    @Test("Test Starting A Macrocycle Ends The One Before")
    func testStartingAMacrocycleEndsTheOneBefore() async throws {
        let manager = await TestManagers.signedInMacrocycleManager()
        let first = try await manager.startMacrocycle(authorId: "me", name: "First", mesocycleIds: ["meso-1"], startedAt: start)
        #expect(await TestManagers.eventually { manager.currentMacrocycle?.id == first.id })
        let second = try await manager.startMacrocycle(authorId: "me", name: "Second", mesocycleIds: ["meso-2"], startedAt: start.addingTimeInterval(60))

        #expect(await TestManagers.eventually { manager.currentMacrocycle?.id == second.id })
        #expect(await TestManagers.eventually { manager.macrocycles.first { $0.id == first.id }?.status == .ended })
    }

    @Test("Test A Saved Macrocycle That Was Never Started Is Not Followed")
    func testASavedMacrocycleThatWasNeverStartedIsNotFollowed() async throws {
        let saved = Macrocycle(authorId: "me", name: "Later", mesocycleIds: ["meso-1"], status: .notStarted)
        let manager = await TestManagers.signedInMacrocycleManager(macrocycles: [saved])

        #expect(manager.currentMacrocycle == nil)
    }

    @Test("Test The Current Mesocycle Schedules From Its Own Start")
    func testTheCurrentMesocycleSchedulesFromItsOwnStart() async throws {
        let manager = await TestManagers.signedInMacrocycleManager()
        let followed = mesocycle("meso-1")
        try await manager.startMacrocycle(authorId: "me", name: "Macro", mesocycleIds: [followed.id], startedAt: start.addingTimeInterval(3600))
        #expect(await TestManagers.eventually { manager.currentMacrocycle != nil })

        #expect(manager.run(for: followed, sessions: [])?.startedAt == start.addingTimeInterval(3600))
        #expect(manager.run(for: mesocycle("elsewhere"), sessions: [])?.startedAt == Date(timeIntervalSince1970: 0))
    }

    @Test("Test Starting Part-Way Picks The Mesocycle And Microcycle")
    func testStartingPartWayPicksTheMesocycleAndMicrocycle() async throws {
        let manager = await TestManagers.signedInMacrocycleManager()
        let second = mesocycle("meso-2", microcycles: 4)
        let saved = Macrocycle(authorId: "me", name: "Macro", mesocycleIds: ["meso-1", second.id], status: .notStarted)

        let started = try await manager.start(saved, atMesocycle: 1, microcycle: 2, now: start)
        #expect(started.status == .active)
        #expect(started.currentMesocycleId == second.id)
        #expect(started.startMicrocycleIndex == 2)
        #expect(started.iteration == 1)
        #expect(await TestManagers.eventually { manager.currentMacrocycle?.id == saved.id })

        let run = try #require(manager.run(for: second, sessions: []))
        let progress = MesocycleSchedule.progress(of: run, sessions: [])
        #expect(progress.currentCycleIndex == 2)
        #expect(progress.cycles[0][0].state == .beforeStart)
        #expect(progress.cycles[1][0].state == .beforeStart)
        #expect(progress.cycles[2][0].state == .open)
    }

    @Test("Test A Mesocycle That Is Done Waits, And Only The Last One Completes The Macrocycle")
    func testOnlyTheLastMesocycleCompletesTheMacrocycle() async throws {
        let manager = await TestManagers.signedInMacrocycleManager()
        let macrocycle = try await manager.startMacrocycle(authorId: "me", name: "Macro", mesocycleIds: ["meso-1", "meso-2"], startedAt: start)
        let first = block("meso-1")

        #expect(try await manager.completeIfFinished(macrocycle, block: nil) == nil)
        #expect(try await manager.completeIfFinished(macrocycle, block: first) == nil)
        #expect(await TestManagers.eventually { manager.currentMacrocycle?.status == .active })

        let onTheLast = macrocycle.keeping(first).goingOn(to: 1, now: start.addingTimeInterval(60))
        let completed = try #require(await manager.completeIfFinished(onTheLast, block: block("meso-2")))
        #expect(completed.status == .completed)
        #expect(completed.finishedBlocks?.map(\.mesocycleId) == ["meso-1", "meso-2"])
        #expect(await TestManagers.eventually { manager.currentMacrocycle?.status == .completed })
    }

    @Test("Test A Macrocycle Put Away Schedules Nothing Until Another Starts")
    func testAMacrocyclePutAwaySchedulesNothing() async throws {
        let manager = await TestManagers.signedInMacrocycleManager()
        let only = mesocycle("meso-1")
        let macrocycle = try await manager.startMacrocycle(authorId: "me", name: "Macro", mesocycleIds: [only.id], startedAt: start)
        #expect(await TestManagers.eventually { manager.run(for: only, sessions: []) != nil })

        try await manager.moveOn(macrocycle.stopped(now: start.addingTimeInterval(60)))
        #expect(await TestManagers.eventually { manager.currentMacrocycle == nil })
        #expect(manager.isPutAway(mesocycleId: only.id))
        #expect(manager.run(for: only, sessions: []) == nil)
        // A mesocycle that was never in a macrocycle is followed the old way.
        #expect(manager.run(for: mesocycle("meso-2"), sessions: []) != nil)

        try await manager.startMacrocycle(authorId: "me", name: "Again", mesocycleIds: [only.id], startedAt: start.addingTimeInterval(120))
        #expect(await TestManagers.eventually { manager.run(for: only, sessions: []) != nil })
    }

    private func block(_ id: String) -> FinishedBlock {
        FinishedBlock(
            mesocycleId: id, name: id, iteration: 1, startedAt: start, endedAt: start.addingTimeInterval(30),
            rounds: [FinishedRound(planned: 1, done: 1, skipped: 0, sets: 3)]
        )
    }

    @Test("Test A Skip Is Recorded Against The Current Mesocycle")
    func testASkipIsRecordedAgainstTheCurrentMesocycle() async throws {
        let manager = await TestManagers.signedInMacrocycleManager()
        let only = mesocycle("meso-1")
        let macrocycle = try await manager.startMacrocycle(authorId: "me", name: "Macro", mesocycleIds: [only.id], startedAt: start)
        let slot = try #require(MesocycleSchedule.progress(of: MesocycleSchedule.Run(mesocycle: only, startedAt: start), sessions: []).next)

        let updated = try await manager.skip(slot, in: macrocycle)

        #expect(updated.currentSkips.map(\.templateId) == ["meso-1-a"])
        let run = MesocycleSchedule.Run(mesocycle: only, startedAt: start, skips: updated.currentSkips)
        #expect(MesocycleSchedule.progress(of: run, sessions: []).isMesocycleComplete)
    }

    @Test("Test Deleting A Macrocycle Removes It")
    func testDeletingAMacrocycleRemovesIt() async throws {
        let saved = Macrocycle(authorId: "me", name: "Later", mesocycleIds: ["meso-1"], status: .notStarted)
        let manager = await TestManagers.signedInMacrocycleManager(macrocycles: [saved])

        try await manager.delete(saved)

        #expect(await TestManagers.eventually { manager.macrocycles.isEmpty })
    }
}
