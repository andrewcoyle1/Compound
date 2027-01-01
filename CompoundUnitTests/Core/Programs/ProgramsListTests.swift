//
//  ProgramsListTests.swift
//  CompoundUnitTests
//

import Foundation
import Testing
@testable import Compound

/// The Programs page, and the page a program or one more block is picked on.
@MainActor
struct ProgramsListTests {

    private let router = SpyProgramRouter()

    private func list(_ interactor: SpyProgramInteractor, isPicking: Bool = false) -> MesocycleLibraryPresenter {
        MesocycleLibraryPresenter(interactor: interactor, router: router, delegate: MesocycleLibraryDelegate(isPicking: isPicking))
    }

    @Test func theProgramFollowedIsAboveTheOthers() {
        let presenter = list(ProgramSamples.followed())
        #expect(presenter.following?.id == "winter")
        #expect(presenter.followingDetail == "Strength, round 3 of 4")
        #expect(presenter.workoutsToGo == 10)
        #expect(presenter.programs.map(\.id) == ["summer"])
        #expect(presenter.following.map(presenter.strip)?.map(\.fraction) == [1, 0.5, 0])
    }

    /// An account from before programs.
    @Test func aBlockWithNoProgramAroundItShowsAsOne() {
        let interactor = SpyProgramInteractor()
        interactor.mesocycles = ProgramSamples.blocks
        interactor.loneRun = MesocycleSchedule.Run(mesocycle: interactor.mesocycles[0], startedAt: ProgramSamples.date)
        let presenter = list(interactor)
        #expect(presenter.following?.name == "Build")
        #expect(presenter.followingDetail == "Round 1 of 6")
    }

    @Test func withNothingFollowedMoreReadyMadeOnesShow() {
        let interactor = SpyProgramInteractor()
        interactor.prebuiltMesocycles = (1...5).map { ProgramSamples.block("ready-\($0)") }
        #expect(list(interactor).following == nil)
        #expect(list(interactor).few(of: .readyMade).count == 4)
        #expect(list(interactor).showsAll(of: .readyMade))

        interactor.mesocycles = ProgramSamples.blocks
        interactor.macrocycles = [ProgramSamples.program("p", ["build"], .active)]
        #expect(list(interactor).few(of: .readyMade).count == 2)
    }

    @Test func aBlockSaysWhereElseItIsAndWhenItWasDone() {
        let interactor = ProgramSamples.followed()
        let shelves = list(interactor).shelves
        interactor.finishedBlocks = ["peak", "strength"].map { id in
            FinishedBlock(
                mesocycleId: id, name: id, iteration: 1, startedAt: TrainingTabFixture.date(month: 2, day: 1),
                endedAt: TrainingTabFixture.date(month: 2, day: 20), rounds: []
            )
        }
        #expect(shelves.detail(of: interactor.mesocycles[1]) == "4 rounds, in 2 programs")
        #expect(shelves.detail(of: interactor.mesocycles[2]) == "3 rounds, done in Feb")
        #expect(shelves.detail(of: ProgramSamples.block("other")) == "4 rounds")
    }

    /// The latest changed first, and an easy round is not a block to pick.
    @Test func yourBlocksAreTheLatestFirst() {
        let interactor = SpyProgramInteractor()
        let old = ProgramSamples.block("old")
        interactor.mesocycles = [old, old.easyRound(now: ProgramSamples.date), ProgramSamples.block("new", modified: 9)]
        #expect(list(interactor).shelves.yours.map(\.id) == ["new", "old"])
    }

    @Test func everythingOpens() {
        let interactor = ProgramSamples.followed()
        let presenter = list(interactor, isPicking: true)
        presenter.onProgramPressed(presenter.programs[0])
        #expect(router.programs.map(\.macrocycle.id) == ["summer"])
        presenter.onBlockPressed(interactor.mesocycles[0], on: .yours)
        #expect(router.edits.map(\.mesocycle.id) == ["build"])
        presenter.onBlockPressed(interactor.mesocycles[0], on: .readyMade)
        #expect(router.readyMade.first?.leavesLibrary == true)
        presenter.onAllPressed(.yours)
        presenter.onFinishedPressed()
        presenter.onImportProgramPressed()
        presenter.onSharePressed(interactor.mesocycles[0])
        #expect(router.shown == ["all-yours", "finished", "import", "share"])
        presenter.onNewProgramPressed()
        #expect(router.newPrograms.count == 1)
    }

    @Test func theScreenReportsItself() {
        let interactor = SpyProgramInteractor()
        list(interactor).onViewAppear()
        list(interactor).onViewDisappear()
        #expect(interactor.trackedScreenEventNames == ["TrainingProgramLibraryView_Appear"])
        #expect(interactor.trackedEventNames == ["TrainingProgramLibraryView_Disappear"])
    }

    @Test func deletingAsksFirstAndAFailureSaysSo() async {
        let interactor = ProgramSamples.followed()
        let presenter = list(interactor)
        presenter.onDeletePressed(presenter.programs[0])
        presenter.showDeleteAlert(mesocycle: interactor.mesocycles[0])
        #expect(router.alertTitles == ["Delete Summer?", "Delete Block?"])
        #expect(interactor.deletedPrograms.isEmpty && interactor.deletedBlocks.isEmpty)

        await presenter.delete(presenter.programs[0])
        await presenter.deleteMesocycle(interactor.mesocycles[0])
        #expect(interactor.deletedPrograms == ["summer"])
        #expect(interactor.deletedBlocks == ["build"])

        interactor.fails = true
        await presenter.deleteMesocycle(interactor.mesocycles[0])
        #expect(router.alertTitles.last == "Unable to Delete Block")
        #expect(interactor.trackedEventNames.last == "TrainingProgramLibraryView_DeleteProgram_Fail")
    }

    // MARK: - New Program

    private func new(_ interactor: SpyProgramInteractor, _ purpose: NewProgramDelegate.Purpose) -> NewProgramPresenter {
        NewProgramPresenter(interactor: interactor, router: router, delegate: NewProgramDelegate(purpose: purpose))
    }

    @Test func oneOfYourBlocksBecomesAProgram() async {
        let interactor = ProgramSamples.followed()
        var made: [String] = []
        let presenter = new(interactor, .program { made.append($0.id) })
        await presenter.onBlockPressed(interactor.mesocycles[2], on: .yours)
        #expect(made == ["of-peak"])
        #expect(router.environmentDismissals == 1)
        presenter.onNewBlockPressed()
        #expect(router.shown == ["create-pushed"])

        interactor.fails = true
        await presenter.onBlockPressed(interactor.mesocycles[0], on: .yours)
        #expect(made.count == 1)
        #expect(!presenter.isSaving)
    }

    /// Whichever way a block is come by, the page closes and the program takes it. Nothing starts.
    @Test func aBlockForAProgramIsHandedOver() async throws {
        let interactor = ProgramSamples.followed()
        var picked: [String] = []
        let presenter = new(interactor, .block { picked.append($0.id) })
        #expect(presenter.isAdding)
        await presenter.onBlockPressed(interactor.mesocycles[0], on: .yours)
        await presenter.onBlockPressed(interactor.mesocycles[1], on: .readyMade)
        let onAdded = try #require(router.readyMade.first?.onAdded)
        onAdded(interactor.mesocycles[1])
        presenter.onNewBlockPressed()
        let onMade = try #require(router.designs.first?.onMade)
        onMade(interactor.mesocycles[2])
        #expect(picked == ["build", "strength", "peak"])
        #expect(router.environmentDismissals == 3)
    }
}
