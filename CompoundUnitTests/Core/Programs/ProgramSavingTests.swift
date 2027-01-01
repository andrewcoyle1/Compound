//
//  ProgramSavingTests.swift
//  CompoundUnitTests
//

import Foundation
import Testing
@testable import Compound

/// What the Programs screens save, through the app's own interactor.
@MainActor
struct ProgramSavingTests {

    private func interactor(_ macrocycles: [Macrocycle], active: String? = nil) async throws -> CoreInteractor {
        let container = DevPreview().container()
        container.register(MacrocycleManager.self, service: await TestManagers.signedInMacrocycleManager(macrocycles: macrocycles))
        container.register(MesocycleManager.self, service: await TestManagers.signedInMesocycleManager(mesocycles: ProgramFixtures.blocks))
        container.register(UserManager.self, service: try await TestManagers.signedInUserManager(.mock))
        let interactor = CoreInteractor(container: container)
        if let active {
            try await container.resolve(UserManager.self)?.updateActiveMesocycleId(mesocycleId: active)
            #expect(await TestManagers.eventually { interactor.currentUser?.submittedActiveMesocycleId == active })
        }
        return interactor
    }

    @Test func aRenameReachesTheProgramsThatAreTheBlockAlone() async throws {
        let interactor = try await interactor([
            ProgramFixtures.program("alone", ["peak"], .ended), ProgramFixtures.program("winter", ["build", "peak"])
        ])
        try await interactor.renameBlock("peak", to: "Top")
        #expect(await TestManagers.eventually { interactor.mesocycles.first { $0.id == "peak" }?.name == "Top" })
        #expect(await TestManagers.eventually { interactor.macrocycles.first { $0.id == "alone" }?.name == "Top" })
        #expect(interactor.macrocycles.first { $0.id == "winter" }?.name == "Winter")
        // Which was put away last is read from this date.
        #expect(interactor.macrocycles.first { $0.id == "alone" }?.dateModified == ProgramFixtures.date)
    }

    @Test func aBlockKeepsTheProgramItHas() async throws {
        let interactor = try await interactor([ProgramFixtures.program("alone", ["peak"])])
        #expect(try await interactor.programOfBlock(ProgramFixtures.blocks[2]).id == "alone")
        let made = try await interactor.programOfBlock(ProgramFixtures.blocks[0])
        #expect(made.status == .notStarted)
        #expect(await TestManagers.eventually { interactor.macrocycles.count == 2 })
        #expect(interactor.currentMacrocycle == nil)
    }

    /// The app would take the block up again by itself, as an account from before programs.
    @Test func deletingTheProgramFollowedStopsFollowingItsBlock() async throws {
        let interactor = try await interactor([ProgramFixtures.program("winter", ["build", "peak"], .active)], active: "build")
        let before = interactor.programSnapshot
        let winter = try #require(interactor.macrocycles.first)
        try await interactor.deleteProgram(winter)
        #expect(await TestManagers.eventually { interactor.macrocycles.isEmpty && interactor.activeMesocycle == nil })
        #expect(interactor.mesocycles.count == 3)

        try await interactor.putBackPrograms(before)
        #expect(await TestManagers.eventually { interactor.currentMacrocycle?.id == "winter" && interactor.activeMesocycle?.id == "build" })
    }

    @Test func aChangeToAnotherProgramLeavesTheOneFollowedAlone() async throws {
        let interactor = try await interactor([
            ProgramFixtures.program("winter", ["build", "peak"], .active), ProgramFixtures.program("summer", ["build", "strength"])
        ], active: "build")
        let summer = try #require(interactor.macrocycles.first { $0.id == "summer" })
        try await interactor.saveMacrocycle(summer.takingOutBlock(at: 0))
        #expect(await TestManagers.eventually { interactor.macrocycles.first { $0.id == "summer" }?.mesocycleIds == ["strength"] })
        #expect(interactor.activeMesocycle?.id == "build")
        #expect(interactor.currentMacrocycle?.id == "winter")
    }

    /// Each start used to make one more.
    @Test func startingABlockAgainUsesTheProgramItHas() async throws {
        let interactor = try await interactor([ProgramFixtures.program("alone", ["peak"], .ended)])
        try await interactor.setActiveMesocycle(mesocycleId: "peak")
        #expect(await TestManagers.eventually { interactor.currentMacrocycle?.id == "alone" })
        #expect(interactor.macrocycles.count == 1)
    }
}
