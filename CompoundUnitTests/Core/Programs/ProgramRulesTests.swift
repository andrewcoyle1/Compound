//
//  ProgramRulesTests.swift
//  CompoundUnitTests
//

import Foundation
import Testing
@testable import Compound

/// What may move in a program, and where its place and its skipped workouts go then.
@MainActor
struct ProgramRulesTests {

    private func skip(_ place: Int) -> CycleSkip {
        CycleSkip(mesocycleIndex: place, cycleIndex: 0, position: 0, templateId: "t\(place)", date: ProgramFixtures.date)
    }

    // MARK: - Moving

    @Test func whatIsDoneAndTheBlockUnderWayStayWhereTheyAre() {
        let program = ProgramFixtures.program("p", ["a", "b", "c", "d"], .active, at: 1)
        #expect(!program.canMoveBlock(from: 0, to: 2))
        #expect(!program.canMoveBlock(from: 1, to: 2))
        #expect(!program.canMoveBlock(from: 2, to: 1))
        #expect(program.canMoveBlock(from: 2, to: 3))
        #expect(!program.canMoveBlock(from: 3, to: 4))
        #expect(program.movingBlock(from: 1, to: 3) == program)
        #expect(program.movingBlock(from: 3, to: 2).mesocycleIds == ["a", "b", "d", "c"])
    }

    @Test func aProgramNotFollowedMovesFreelyAndKeepsItsPlace() {
        var program = ProgramFixtures.program("p", ["a", "b", "a"], .ended, at: 2)
        program.skips = [skip(0), skip(2)]
        let moved = program.movingBlock(from: 2, to: 0)
        #expect(moved.mesocycleIds == ["a", "a", "b"])
        #expect(moved.mesocycleIndex == 0)
        #expect(moved.skips.map(\.templateId) == ["t0", "t2"])
        #expect(moved.skips.map(\.mesocycleIndex) == [1, 0])
    }

    // MARK: - Taking out and adding

    @Test func aBlockDoneComesOutWithoutMovingThePlace() {
        var program = ProgramFixtures.program("p", ["a", "b", "c"], .active, at: 1)
        program.skips = [skip(0), skip(1)]
        #expect(!program.canTakeOutBlock(at: 1))
        let left = program.takingOutBlock(at: 0)
        #expect(left.mesocycleIds == ["b", "c"])
        #expect(left.currentMesocycleId == "b")
        #expect(left.skips.map(\.templateId) == ["t1"])
        #expect(left.currentSkips.count == 1)
    }

    @Test func theLastBlockStays() {
        #expect(!ProgramFixtures.program("p", ["a"]).canTakeOutBlock(at: 0))
    }

    @Test func takingOutTheBlockAProgramWasPutAwayAtStartsTheNextFromItsFirstRound() {
        var program = ProgramFixtures.program("p", ["a", "b"], .ended, at: 1)
        program.startMicrocycleIndex = 3
        let now = ProgramFixtures.date.addingTimeInterval(60)
        let left = program.takingOutBlock(at: 1, now: now)
        #expect(left.currentMesocycleId == "a")
        #expect(left.startMicrocycleIndex == nil)
        #expect(left.mesocycleStartedAt == now)
    }

    @Test func oneMoreBlockGivesADoneProgramSomethingToCome() {
        let program = ProgramFixtures.program("p", ["a"], .completed).addingBlock("b")
        #expect(program.status == .active)
        #expect(program.mesocycleIds == ["a", "b"])
        #expect(program.mesocycleIndex == 0)
    }

    @Test func startingAgainLeavesOutTheEasyRounds() {
        let easy = ProgramFixtures.block("a").easyRound(now: ProgramFixtures.date).id
        let ready = ProgramFixtures.program("p", ["a", easy, "b", "a"]).readyToStart(at: 3)
        #expect(ready.program.mesocycleIds == ["a", "b", "a"])
        #expect(ready.place == 2)
    }

    // MARK: - The list

    /// Starting one block alone used to make a new program each time.
    @Test func theSameBlockAloneShowsOnce() {
        let programs = [
            ProgramFixtures.program("old", ["build"], .ended, modified: 1),
            ProgramFixtures.program("latest", ["build"], .ended, modified: 9),
            ProgramFixtures.program("both", ["build", "peak"], modified: 2),
            ProgramFixtures.program("followed", ["peak"], .active, modified: 3),
            ProgramFixtures.program("gone", ["deleted"], modified: 4)
        ]
        #expect(Program.list(programs, mesocycles: ProgramFixtures.blocks).map(\.id) == ["followed", "latest", "both"])
        #expect(Program.single(of: "build", in: programs)?.id == "latest")
        #expect(Program.single(of: "strength", in: programs) == nil)
    }

    @Test func aProgramOfOneBlockGoesByItsBlocksName() {
        #expect(Program(ProgramFixtures.program("winter", ["build"]), mesocycles: ProgramFixtures.blocks).name == "Build")
        let program = Program(ProgramFixtures.program("winter", ["build", "peak", "gone"]), mesocycles: ProgramFixtures.blocks)
        #expect(program.name == "Winter")
        #expect(program.summary == "2 blocks, 9 rounds")
    }

    @Test func workoutsToGoCountTheRestOfTheProgram() throws {
        let interactor = ProgramFixtures.followed()
        let program = interactor.program(interactor.macrocycles[0])
        let progress = try #require(interactor.progress(of: program))
        // Two rounds left of Strength and three of Peak, of two workouts each.
        #expect(program.workoutsToGo(progress: progress) == 10)
        #expect(program.blocks.map { program.state(of: $0) } == [.done, .now, .later])
        #expect(program.blocks.map { program.fraction(of: $0, progress: progress) } == [1, 0.5, 0])
    }

    /// The same block waits in another program, which is not followed and has no progress.
    @Test func aBlockUnderWayElsewhereIsNotUnderWayHere() {
        let interactor = ProgramFixtures.followed()
        let summer = interactor.program(interactor.macrocycles[1])
        #expect(interactor.progress(of: summer) == nil)
        #expect(summer.blocks.allSatisfy { summer.state(of: $0) == .later })
    }
}
