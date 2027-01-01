//
//  MacrocycleDetailPresenterTests.swift
//  CompoundUnitTests
//

import Foundation
import Testing
@testable import Compound

/// A program's page: what it says, and that everything done there is saved at once and can be undone.
@MainActor
struct MacrocycleDetailPresenterTests {

    private let router = SpyProgramRouter()

    private func screen(_ interactor: SpyProgramInteractor, _ index: Int = 0, change: ProgramChange? = nil) -> MacrocycleDetailPresenter {
        MacrocycleDetailPresenter(
            interactor: interactor, router: router, delegate: MacrocycleDetailDelegate(macrocycle: interactor.macrocycles[index], change: change)
        )
    }

    @Test func eachBlockSaysWhereItIs() {
        let interactor = ProgramFixtures.followed()
        let presenter = screen(interactor)
        #expect(presenter.program.blocks.map(presenter.detail) == ["6 rounds, done", "Now, round 3 of 4", "3 rounds, 2 workouts each"])
        #expect(presenter.footFigure.0 == "10")
        #expect(presenter.footFigure.1 == "workouts to go")
        #expect(presenter.main == .nextWorkout)

        let other = screen(interactor, 1)
        #expect(other.detail(of: other.program.blocks[0]) == "4 rounds, 2 workouts each")
        #expect(other.footFigure.0 == "10")
        #expect(other.footFigure.1 == "rounds")
        #expect(other.main == .start)
    }

    @Test func theMainButtonOpensTheNextWorkout() {
        screen(ProgramFixtures.followed()).onMainPressed()
        #expect(router.workouts.first?.workoutTemplate.id == "strength-push")
        #expect(router.workouts.first?.mesocycleId == "strength")
        #expect(router.workouts.first?.microcycleIndex == 3)
    }

    // MARK: - Names

    @Test func aBlockIsRenamedEverywhereAndBack() async {
        let interactor = ProgramFixtures.followed()
        let presenter = screen(interactor)
        presenter.onRenamePressed(presenter.program.blocks[1])
        #expect(presenter.othersWithName == ["Summer"])
        presenter.endNaming()
        await presenter.onRenamed(presenter.program.blocks[1], to: "Heavy")
        #expect(interactor.mesocycles[1].name == "Heavy")
        #expect(presenter.change?.kind == .renamed)
        await presenter.onUndoPressed()
        #expect(interactor.mesocycles[1].name == "Strength")
        #expect(presenter.change == nil)
    }

    @Test func aProgramIsRenamedAndBack() async {
        let interactor = ProgramFixtures.followed()
        let presenter = screen(interactor)
        await presenter.onRenamed("Dark Months")
        #expect(presenter.program.name == "Dark Months")
        #expect(interactor.mesocycles.map(\.name) == ["Build", "Strength", "Peak"])
        await presenter.onUndoPressed()
        #expect(presenter.program.name == "Winter")
    }

    /// One block and its program share a name, so changing it changes the block's.
    @Test func aProgramOfOneBlockRenamesTheBlock() async {
        let interactor = ProgramFixtures.followed()
        interactor.macrocycles.append(ProgramFixtures.program("alone", ["peak"]))
        let presenter = screen(interactor, 2)
        await presenter.onRenamed("Top")
        #expect(interactor.mesocycles[2].name == "Top")
        #expect(presenter.program.name == "Top")
    }

    @Test func aTapElsewhereEndsNamingInsteadOfOpening() {
        let presenter = screen(ProgramFixtures.followed())
        presenter.onRenamePressed(presenter.program.blocks[1])
        presenter.onBlockPressed(presenter.program.blocks[0])
        #expect(presenter.namingPlace == nil)
        #expect(router.edits.isEmpty)
        presenter.onBlockPressed(presenter.program.blocks[0])
        #expect(router.edits.first?.place == 0)
        #expect(router.edits.first?.macrocycle?.id == "winter")
    }

    // MARK: - Its blocks

    @Test func blocksMoveAndComeOutWithAWayBack() async {
        let interactor = ProgramFixtures.followed()
        let presenter = screen(interactor, 1)
        let first = presenter.program.blocks[0]
        #expect(!presenter.canMove(first, by: -1))
        #expect(presenter.canMove(first, by: 1))
        await presenter.onMovePressed(first, by: 1)
        #expect(presenter.program.blocks.map(\.mesocycle.id) == ["build", "strength"])
        await presenter.onUndoPressed()
        #expect(presenter.program.blocks.map(\.mesocycle.id) == ["strength", "build"])

        await presenter.onDropped("1", on: presenter.program.blocks[0])
        #expect(presenter.program.blocks.map(\.mesocycle.id) == ["build", "strength"])
        await presenter.onTakeOutPressed(presenter.program.blocks[0])
        #expect(presenter.program.blocks.map(\.mesocycle.id) == ["strength"])
        #expect(presenter.change?.kind == .takenOut)
        #expect(!presenter.canTakeOut(presenter.program.blocks[0]))
    }

    /// A block that was deleted leaves a gap in the places, which a move steps over.
    @Test func aMoveStepsOverABlockThatIsGone() async {
        let interactor = ProgramFixtures.followed()
        interactor.macrocycles.append(ProgramFixtures.program("gap", ["build", "gone", "peak"]))
        let presenter = screen(interactor, 2)
        await presenter.onMovePressed(presenter.program.blocks[1], by: -1)
        #expect(presenter.program.blocks.map(\.mesocycle.id) == ["peak", "build"])
    }

    @Test func aBlockPickedGoesLast() async {
        let interactor = ProgramFixtures.followed()
        let presenter = screen(interactor)
        presenter.onAddPressed()
        #expect(router.newPrograms.count == 1)
        await presenter.add(interactor.mesocycles[0])
        #expect(presenter.program.blocks.map(\.mesocycle.id) == ["build", "strength", "peak", "build"])
        #expect(presenter.change?.kind == .added)
    }

    @Test func aFailedSaveSaysSoAndOffersNoUndo() async {
        let interactor = ProgramFixtures.followed()
        interactor.fails = true
        let presenter = screen(interactor)
        await presenter.onRenamed("Dark Months")
        #expect(presenter.change == nil)
        #expect(interactor.trackedEventNames.last == "MacrocycleDetailView_Save_Fail")
        #expect(!presenter.isSaving)
    }

    // MARK: - Starting and deleting

    @Test func aStartComesBackWithItsUndo() {
        let presenter = screen(ProgramFixtures.followed(), 1)
        presenter.onStartPressed(at: presenter.program.blocks[1])
        #expect(router.starts.first?.place == 1)
        router.starts.first?.onStarted(ProgramChange(kind: .started) { })
        #expect(presenter.change?.undoTitle == "Started. Undo")
    }

    @Test func deletingAsksAndThenLeaves() async {
        let interactor = ProgramFixtures.followed()
        let presenter = screen(interactor)
        presenter.onDeletePressed()
        #expect(router.alertTitles == ["Delete Winter?"])
        #expect(interactor.deletedPrograms.isEmpty)
        await presenter.delete()
        #expect(interactor.deletedPrograms == ["winter"])
        #expect(router.shown == ["back"])
    }
}

/// Where a program starts.
@MainActor
struct ProgramStartPresenterTests {

    private let router = SpyProgramRouter()

    private func screen(_ interactor: SpyProgramInteractor, _ index: Int, at place: Int = 0, onStarted: @escaping @MainActor (ProgramChange) -> Void = { _ in }) -> ProgramStartPresenter {
        ProgramStartPresenter(
            interactor: interactor, router: router,
            delegate: ProgramStartDelegate(macrocycle: interactor.macrocycles[index], place: place, onStarted: onStarted)
        )
    }

    @Test func itStartsAtTheBeginningAndSaysWhatStops() async {
        let interactor = ProgramFixtures.followed()
        let presenter = screen(interactor, 1)
        #expect(presenter.mainTitle == "Start from the Beginning")
        #expect(presenter.note?.title == "Winter stops here")
        await presenter.onStartPressed()
        #expect(interactor.started == [.init(programId: "summer", place: 0, round: 0)])
        #expect(router.environmentDismissals == 1)
    }

    @Test func whatComesBeforeTheStartCountsAsDone() async {
        let interactor = ProgramFixtures.followed()
        var changes: [ProgramChange.Kind] = []
        let presenter = screen(interactor, 1, at: 1) { changes.append($0.kind) }
        #expect(presenter.blocks.map(presenter.detail) == ["counts as done", "6 rounds"])
        presenter.onRoundPressed(2)
        #expect(presenter.mainTitle == "Start at Build, Round 3")
        await presenter.onStartPressed()
        #expect(interactor.started == [.init(programId: "summer", place: 1, round: 2)])
        #expect(changes == [.started])
    }

    @Test func anotherBlockBeginsAtItsFirstRound() {
        let presenter = screen(ProgramFixtures.followed(), 1, at: 1)
        presenter.onRoundPressed(5)
        presenter.onBlockPressed(presenter.blocks[0])
        #expect(presenter.round == 0)
    }

    @Test func startingTheOneBeingFollowedMovesThePlace() {
        #expect(screen(ProgramFixtures.followed(), 0).note?.title == "You’re following this one")
        let interactor = ProgramFixtures.followed()
        interactor.macrocycles.removeFirst()
        #expect(screen(interactor, 0).note == nil)
    }

    @Test func aFailedStartStays() async {
        let interactor = ProgramFixtures.followed()
        interactor.fails = true
        let presenter = screen(interactor, 1)
        await presenter.onStartPressed()
        #expect(router.environmentDismissals == 0)
        #expect(!presenter.isStarting)
    }
}
