//
//  WorkoutTrackerStageTests.swift
//  CompoundUnitTests
//

import Testing
import Foundation
@testable import Compound

/// One set at a time: which part of the workout shows, a figure turned or typed, a set fixed on a
/// copy, a timed set held against the clock, and a set put back or moved.
@MainActor
struct WorkoutTrackerStageTests {

    private let start = Date(timeIntervalSince1970: 1_000_000)

    private func makeScreen(_ weights: [Double] = [60, 60, 60], propagates: Bool = false) throws -> WorkoutTrackerTypingScreen {
        try WorkoutTrackerTypingScreen(weights: weights, propagateChanges: propagates)
    }

    private func makeHoldScreen() throws -> (presenter: WorkoutTrackerPresenter, interactor: WorkoutTrackerInteractorDouble) {
        let sets = ["s1", "s2"].enumerated().map { offset, id in
            WorkoutSetModel(id: id, authorId: "author-1", index: offset + 1, durationSec: 60, isWarmup: false, dateCreated: start)
        }
        let interactor = WorkoutTrackerInteractorDouble()
        interactor.activeSession = WorkoutSessionModel(
            id: "session-1", authorId: "author-1", name: "Core", dateCreated: start,
            exercises: [WorkoutExerciseModel(
                id: "e1", authorId: "author-1", templateId: "t1", name: "Plank", trackingMode: .timeOnly, index: 1, sets: sets
            )]
        )
        return (try WorkoutTrackerPresenter(interactor: interactor, router: WorkoutTrackerRouterDouble()), interactor)
    }

    private func sets(_ presenter: WorkoutTrackerPresenter) -> [WorkoutSetModel] {
        presenter.workoutSession.exercises[0].sets
    }

    // MARK: - The moments

    @Test func theScreenGoesFromSetToRestToSetToDone() throws {
        let screen = try makeScreen([60, 60])
        #expect(screen.presenter.moment == .set)

        screen.presenter.tapSlot()
        #expect(screen.presenter.moment == .between)

        screen.presenter.onSkipRestPressed()
        #expect(screen.presenter.moment == .set)

        screen.presenter.tapSlot()
        #expect(screen.presenter.moment == .allDone)
        #expect(screen.presenter.loggedSets == 2)
    }

    /// The next set's rulers open while the rest runs on.
    @Test func theNextSetOpensDuringTheRest() throws {
        let screen = try makeScreen()
        screen.presenter.tapSlot()

        screen.presenter.onNextSetPressed()

        #expect(screen.presenter.moment == .set)
        #expect(screen.presenter.isRestActive)
        #expect(screen.presenter.figureSet?.set.id == "s2")
    }

    @Test func theListPauseAndEmptyShowThemselves() throws {
        let screen = try makeScreen()
        screen.presenter.onNamePressed()
        #expect(screen.presenter.moment == .list)
        screen.presenter.onNamePressed()
        screen.presenter.onPauseResumePressed()
        #expect(screen.presenter.moment == .paused)
        screen.presenter.onPauseResumePressed()

        screen.presenter.deleteExercise("e1")
        #expect(screen.presenter.moment == .empty)
        #expect(screen.presenter.primarySlotTitle == "Find an Exercise")
    }

    // MARK: - The figures

    @Test func aRulerChangesTheNextSet() throws {
        let screen = try makeScreen()

        screen.presenter.setFigure(.weight, to: 62.5)
        screen.presenter.setFigure(.reps, to: 11)

        #expect(sets(screen.presenter)[0].weightKg == 62.5)
        #expect(sets(screen.presenter)[0].reps == 11)
        #expect(screen.presenter.rulers.map(\.metric) == [.weight, .reps])
        #expect(screen.presenter.rulers.map(\.value) == [62.5, 11])
    }

    /// Emptied on the way to another number, the set keeps what it had until there is one.
    @Test func typingAFigureSetsItKeyByKey() throws {
        let screen = try makeScreen()
        let reps = try #require(screen.presenter.rulers.first { $0.metric == .reps })
        screen.presenter.onFigurePressed(reps)
        var entry = try #require(screen.presenter.stage.typing?.entry)

        entry.press(.delete)
        screen.presenter.onKeypadChanged(entry)
        #expect(sets(screen.presenter)[0].reps == 8)

        entry.press(.digit(1))
        screen.presenter.onKeypadChanged(entry)
        entry.press(.digit(2))
        screen.presenter.onKeypadChanged(entry)
        #expect(sets(screen.presenter)[0].reps == 12)

        screen.presenter.onKeypadDone()
        #expect(screen.presenter.stage.typing == nil)
    }

    /// A time is typed as it reads: 1, 3, 0 is a minute and a half.
    @Test func aTimeIsTypedAsItReads() throws {
        let (presenter, _) = try makeHoldScreen()
        presenter.onTypeTimePressed()
        #expect(presenter.primarySlot == .log(exerciseId: "e1", setId: "s1"))
        presenter.onFigurePressed(try #require(presenter.rulers.first))
        var entry = try #require(presenter.stage.typing?.entry)
        for digit in [1, 3, 0] { entry.press(.digit(digit)) }

        presenter.onKeypadChanged(entry)

        #expect(sets(presenter)[0].durationSec == 90)
        #expect(WorkoutTrackerPresenter.digits(ofSeconds: 90) == 130)
    }

    // MARK: - The scale

    @Test func theWeightRulerKeepsToWhatTheEquipmentMakes() throws {
        let rack = RulerScale(values: [10, 12.5, 15, 20, 30], marksPerNumber: 2)
        #expect(rack.lastMark == 4)
        #expect(rack.mark(for: 19) == 3)
        #expect(rack.value(at: 2) == 15)
        #expect(rack.value(at: 99) == 30)
        #expect(RulerScale(values: [], marksPerNumber: 2).value(at: 0) == 0)
        #expect(WorkoutTrackerPresenter.marksPerNumber(step: 2.5) == 4)
        #expect(WorkoutTrackerPresenter.marksPerNumber(step: 1) == 10)
        #expect(WorkoutTrackerPresenter.marksPerNumber(step: 3) == 4)
    }

    // MARK: - Fixing

    /// A logged set is changed on a copy: nothing happens to the workout until it is saved.
    @Test func aLoggedSetIsFixedOnACopy() throws {
        let screen = try makeScreen()
        screen.presenter.tapSlot()
        let loggedAt = sets(screen.presenter)[0].completedAt
        let tile = try #require(screen.presenter.tiles.first)

        screen.presenter.onTilePressed(tile)
        #expect(screen.presenter.moment == .fixing)
        #expect(screen.presenter.primarySlotTitle == "Save the Change")
        screen.presenter.setFigure(.reps, to: 6)
        #expect(sets(screen.presenter)[0].reps == 8)

        screen.presenter.tapSlot()

        #expect(sets(screen.presenter)[0].reps == 6)
        #expect(sets(screen.presenter)[0].completedAt == loggedAt)
        #expect(screen.presenter.stage.fixing == nil)
        // Saving a change logs nothing.
        #expect(sets(screen.presenter)[1].completedAt == nil)
    }

    @Test func cancellingAFixLeavesTheSetAlone() throws {
        let screen = try makeScreen()
        let later = try #require(screen.presenter.tiles.last)
        screen.presenter.onTilePressed(later)
        screen.presenter.setFigure(.weight, to: 90)

        screen.presenter.onCancelFixPressed()

        #expect(screen.weights == [60, 60, 60])
        #expect(screen.presenter.moment == .set)
    }

    // MARK: - Holding

    @Test func aTimedSetIsLoggedWithTheTimeHeld() throws {
        let (presenter, interactor) = try makeHoldScreen()
        let now = Date()
        #expect(presenter.primarySlotTitle == "Start the Clock")

        presenter.onPrimarySlotPressed(at: now)
        #expect(presenter.moment == .holding)
        #expect(presenter.primarySlotTitle == "Stop and Log")

        presenter.onPrimarySlotPressed(at: now.addingTimeInterval(47))

        #expect(sets(presenter)[0].durationSec == 47)
        #expect(sets(presenter)[0].completedAt != nil)
        #expect(presenter.hold == nil)
        #expect(interactor.startedRests.count == 1)
    }

    /// A double tap on Start doesn't stop the clock it has just started.
    @Test func aDoubleTapStartsTheClockOnce() throws {
        let (presenter, _) = try makeHoldScreen()
        let now = Date()
        presenter.onPrimarySlotPressed(at: now)
        presenter.onPrimarySlotPressed(at: now.addingTimeInterval(0.2))
        #expect(presenter.moment == .holding)
        #expect(sets(presenter)[0].completedAt == nil)
    }

    // MARK: - Put back and move

    @Test func aDeletedSetCanBePutBackWhereItWas() throws {
        let screen = try makeScreen([60, 70, 80])
        screen.presenter.workoutSession.exercises[0].sets.remove(at: 1)
        #expect(screen.presenter.stage.removed != nil)

        screen.presenter.onPutBackPressed()

        #expect(screen.weights == [60, 70, 80])
        #expect(screen.presenter.stage.removed == nil)
    }

    /// The offer goes once the next set is logged.
    @Test func loggingASetEndsTheOfferToPutOneBack() throws {
        let screen = try makeScreen()
        screen.presenter.workoutSession.exercises[0].sets.remove(at: 2)
        screen.presenter.tapSlot()
        #expect(screen.presenter.stage.removed == nil)
    }

    @Test func aSetMovedToAnotherExerciseIsNotADeletedOne() throws {
        let screen = try makeScreen()
        var other = screen.presenter.workoutSession.exercises[0]
        other = WorkoutExerciseModel(
            id: "e2", authorId: "author-1", templateId: "template-e2", name: "Row", trackingMode: .weightReps, index: 2,
            sets: other.sets.prefix(1).map { set in
                WorkoutSetModel(id: "r1", authorId: "author-1", index: 1, reps: set.reps, weightKg: 40, isWarmup: false, dateCreated: start)
            }
        )
        screen.presenter.workoutSession.exercises.append(other)
        screen.presenter.tapSlot()

        screen.presenter.onMoveSet("s1", to: "e2")

        #expect(sets(screen.presenter).map(\.id) == ["s2", "s3"])
        #expect(screen.presenter.workoutSession.exercises[1].sets.map(\.id) == ["s1"])
        #expect(screen.presenter.stage.removed == nil)
    }

    // MARK: - The list and the swap

    /// Dragged onto another, an exercise takes its place, and the open one stays open.
    @Test func anExerciseDroppedOnAnotherTakesItsPlace() throws {
        let screen = try makeScreen()
        for id in ["e2", "e3"] {
            let set = WorkoutSetModel(id: "\(id)-1", authorId: "author-1", index: 1, reps: 8, weightKg: 40, isWarmup: false, dateCreated: start)
            screen.presenter.workoutSession.exercises.append(WorkoutExerciseModel(
                id: id, authorId: "author-1", templateId: "template-\(id)", name: id, trackingMode: .weightReps, index: 2, sets: [set]
            ))
        }
        let first = try #require(screen.presenter.listItems.first)

        screen.presenter.onListItemDropped("e3", on: first)

        #expect(screen.presenter.workoutSession.exercises.map(\.id) == ["e3", "e1", "e2"])
        #expect(screen.presenter.currentExercise?.id == "e1")
    }

    /// The plan's alternatives come first, then what trains the same main muscle, done lately first.
    @Test func theSwapOffersThePlansChoicesThenTheSameMuscle() throws {
        let screen = try makeScreen()
        func model(_ id: String, _ muscle: Muscles) -> ExerciseModel {
            var model = ExerciseModel.mock
            model.id = id
            model.muscleGroups = [muscle: .primary]
            return model
        }
        let muscles = Array(Muscles.allCases.prefix(2))
        screen.interactor.allExercises = [
            model("template-e1", muscles[0]), model("same", muscles[0]), model("done", muscles[0]),
            model("other", muscles[1]), model("planned", muscles[1])
        ]
        var past = try #require(screen.interactor.activeSession)
        past.exercises = [WorkoutExerciseModel(
            id: "p1", authorId: "author-1", templateId: "done", name: "Done", trackingMode: .weightReps, index: 1,
            sets: [WorkoutSetModel(id: "p", authorId: "author-1", index: 1, reps: 12, weightKg: 50, isWarmup: false, completedAt: start, dateCreated: start)]
        )]
        past.endSession(at: start)
        screen.interactor.workoutSessions = [past]
        screen.presenter.workoutSession.exercises[0].substituteExerciseIds = ["planned"]

        let choices = screen.presenter.swapChoices(for: screen.presenter.workoutSession.exercises[0])

        #expect(choices.map(\.id) == ["planned", "done", "same"])
        #expect(choices.map { $0.last != nil } == [false, true, false])
    }

    // MARK: - A weight that can't be loaded

    private func makeBarScreen() throws -> WorkoutTrackerTypingScreen {
        let screen = try makeScreen([80, 80])
        screen.interactor.favouriteGymProfile = RackFixtures.gym
        screen.presenter.workoutSession.exercises[0].equipmentVariations = [
            EquipmentVariation(id: "bar", resistanceEquipment: [RackFixtures.barbell])
        ]
        return screen
    }

    @Test func aWeightThatCannotBeLoadedIsSaidOnceTyped() throws {
        let screen = try makeBarScreen()
        #expect(screen.presenter.unloadable == nil)

        let ruler = try #require(screen.presenter.rulers.first { $0.metric == .weight })
        screen.presenter.onFigurePressed(ruler)
        screen.presenter.onKeypadChanged(KeypadEntry(81, fractionDigits: 2))
        #expect(screen.presenter.unloadable == nil)
        screen.presenter.onKeypadDone()

        #expect(screen.presenter.unloadable?.below == 80)
        #expect(screen.presenter.unloadable?.above == 85)

        screen.presenter.onLoadablePressed(85)
        #expect(sets(screen.presenter)[0].weightKg == 85)
        #expect(screen.presenter.unloadable == nil)
    }

    @Test func theMissingPlateGoesOnTheRackAndTheWeightStays() async throws {
        let screen = try makeBarScreen()
        screen.presenter.setFigure(.weight, to: 81)
        let missing = try #require(screen.presenter.unloadable?.missing)

        screen.presenter.onAddMissingPressed(missing)
        #expect(await TestManagers.eventually { !screen.interactor.savedGyms.isEmpty })

        #expect(screen.interactor.savedGyms.last?.rack(.plate, unit: .kilograms).last?.weight == 0.5)
        #expect(sets(screen.presenter)[0].weightKg == 81)
        #expect(screen.presenter.unloadable == nil)
    }
}
