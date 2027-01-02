//
//  WorkoutTrackerUndoTests.swift
//  CompoundUnitTests
//

import Testing
import Foundation
@testable import Compound

/// A set logged by mistake, and the next set deleted. Warm-ups run into each other with no rest, so the
/// card that offers Undo never shows between them.
@MainActor
struct WorkoutTrackerUndoTests {

    private let start = Date(timeIntervalSince1970: 1_000_000)

    /// Bench Press with two sets, then Row with two warm-ups and a working set.
    private func makeScreen() throws -> (presenter: WorkoutTrackerPresenter, interactor: WorkoutTrackerInteractorDouble) {
        func set(_ id: String, _ index: Int, isWarmup: Bool = false) -> WorkoutSetModel {
            WorkoutSetModel(id: id, authorId: "author-1", index: index, reps: 8, weightKg: 60, isWarmup: isWarmup, dateCreated: start)
        }
        func exercise(_ id: String, _ name: String, _ index: Int, _ sets: [WorkoutSetModel]) -> WorkoutExerciseModel {
            WorkoutExerciseModel(
                id: id, authorId: "author-1", templateId: "template-\(id)", name: name, trackingMode: .weightReps, index: index, sets: sets
            )
        }
        let interactor = WorkoutTrackerInteractorDouble()
        interactor.workoutSettings.propagateChanges = false
        interactor.activeSession = WorkoutSessionModel(
            id: "session-1", authorId: "author-1", name: "Pull Day", dateCreated: start,
            exercises: [
                exercise("e1", "Bench Press", 1, [set("s1", 1), set("s2", 2)]),
                exercise("e2", "Row", 2, [set("w1", 1, isWarmup: true), set("w2", 2, isWarmup: true), set("r1", 3)])
            ]
        )
        let presenter = try WorkoutTrackerPresenter(interactor: interactor, router: WorkoutTrackerRouterDouble(), saveRetryBackoff: .testImmediate)
        return (presenter, interactor)
    }

    private func isLogged(_ id: String, in presenter: WorkoutTrackerPresenter) -> Bool {
        presenter.workoutSession.exercises.flatMap(\.sets).first { $0.id == id }?.completedAt != nil
    }

    private func tile(_ id: String, in presenter: WorkoutTrackerPresenter) throws -> SetTile {
        try #require(presenter.tiles.first { $0.id == id })
    }

    // MARK: - Logged by mistake

    /// Setting up the next exercise during the rest, and logging its warm-up instead: one Undo takes the set
    /// back and the rest carries on.
    @Test func undoingAWarmupGivesBackTheRestItCutShort() throws {
        let (presenter, interactor) = try makeScreen()
        presenter.logSet("s1", in: "e1")
        presenter.logSet("s2", in: "e1")
        let restEnd = try #require(presenter.runningRestEnd)
        presenter.onNextSetPressed()

        presenter.tapSlot()
        #expect(isLogged("w1", in: presenter))
        #expect(!presenter.isRestActive)
        #expect(presenter.undoableSet?.set.id == "w1")

        presenter.onUndoLogPressed()

        #expect(!isLogged("w1", in: presenter))
        #expect(isLogged("s2", in: presenter))
        #expect(presenter.nextLog?.setId == "w1")
        #expect(presenter.undoableSet == nil)
        let resumed = try #require(interactor.restEndTime)
        #expect(abs(resumed.timeIntervalSince(restEnd)) < 2)
    }

    /// Where a rest follows, its own card has Undo, and no second one shows.
    @Test func aSetWithARestAfterItHasNoSecondUndo() throws {
        let (presenter, _) = try makeScreen()
        presenter.logSet("s1", in: "e1")
        #expect(presenter.moment == .between)
        #expect(presenter.undoableSet == nil)
    }

    @Test func theLastSetOfTheWorkoutCanBeUndone() throws {
        let (presenter, _) = try makeScreen()
        for id in ["s1", "s2"] { presenter.logSet(id, in: "e1") }
        for id in ["w1", "w2", "r1"] { presenter.logSet(id, in: "e2") }
        #expect(presenter.moment == .allDone)
        #expect(presenter.undoableSet?.set.id == "r1")

        presenter.onUndoLogPressed()

        #expect(presenter.moment == .set)
        #expect(presenter.nextLog?.setId == "r1")
    }

    /// Any logged set, not only the last, from its tile.
    @Test func anEarlierSetCanBeMarkedNotDone() throws {
        let (presenter, _) = try makeScreen()
        presenter.onListExercisePressed("e2")
        presenter.logSet("w1", in: "e2")
        presenter.logSet("w2", in: "e2")
        presenter.onTilePressed(try tile("w1", in: presenter))
        #expect(try tile("w1", in: presenter).isLogged)

        presenter.onNotDonePressed("w1", in: "e2")

        #expect(presenter.stage.fixing == nil)
        #expect(!isLogged("w1", in: presenter))
        #expect(isLogged("w2", in: presenter))
        #expect(presenter.nextLog?.setId == "w1")
        #expect(try !tile("w1", in: presenter).isLogged)
    }

    // MARK: - The next set

    /// A tap on the next set's tile offers to delete it, and a second tap puts that away.
    @Test func theNextSetsTileShowsWhatCanBeDoneWithIt() throws {
        let (presenter, _) = try makeScreen()
        #expect(!presenter.showsNextSetActions)

        presenter.onTilePressed(try tile("s1", in: presenter))
        #expect(presenter.showsNextSetActions)
        #expect(!presenter.canGoBackToRest)

        presenter.onTilePressed(try tile("s1", in: presenter))
        #expect(!presenter.showsNextSetActions)
    }

    @Test func deletingTheNextSetMovesOnAndCanBePutBack() throws {
        let (presenter, _) = try makeScreen()
        presenter.onListExercisePressed("e2")
        presenter.onTilePressed(try tile("w1", in: presenter))

        presenter.workoutSession.exercises[1].sets.removeFirst()

        #expect(presenter.nextLog?.setId == "w2")
        #expect(!presenter.showsNextSetActions)

        presenter.onPutBackPressed()
        #expect(presenter.nextLog?.setId == "w1")
    }

    /// The way out that used to be missing: the only button was the one that logs.
    @Test func theNextExerciseIsSetUpWithoutLoggingIt() throws {
        let (presenter, _) = try makeScreen()
        presenter.logSet("s1", in: "e1")
        presenter.logSet("s2", in: "e1")
        #expect(!presenter.canGoBackToRest)
        presenter.onNextSetPressed()
        #expect(presenter.canGoBackToRest)
        presenter.setFigure(.weight, to: 40)

        presenter.onNextSetClosed()

        #expect(presenter.moment == .between)
        #expect(presenter.isRestActive)
        #expect(presenter.workoutSession.exercises[1].sets[0].weightKg == 40)
        #expect(!isLogged("w1", in: presenter))
    }
}
