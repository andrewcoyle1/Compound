//
//  WorkoutTrackerPrimarySlotTests.swift
//  CompoundUnitTests
//

import Testing
import Foundation
@testable import Compound

/// The button at the foot of the tracker on the live screen: a double tap logs once, it never skips
/// a rest, and a paused workout resumes from it.
@MainActor
struct WorkoutTrackerPrimarySlotTests {

    private func makeScreen() throws -> (WorkoutTrackerPresenter, WorkoutTrackerInteractorDouble) {
        let interactor = WorkoutTrackerInteractorDouble()
        interactor.activeSession = WorkoutSessionModel(
            id: "session-1", authorId: "author-1", name: "Legs", dateCreated: Date(),
            exercises: [
                WorkoutExerciseModel(
                    id: "e1", authorId: "author-1", templateId: "t1", name: "Squat", trackingMode: .weightReps, index: 1,
                    sets: ["s1", "s2"].map { id in
                        WorkoutSetModel(id: id, authorId: "author-1", index: 1, reps: 5, weightKg: 100, isWarmup: false, completedAt: nil, dateCreated: Date())
                    }
                )
            ]
        )
        return (try WorkoutTrackerPresenter(interactor: interactor, router: WorkoutTrackerRouterDouble()), interactor)
    }

    private func loggedCount(_ presenter: WorkoutTrackerPresenter) -> Int {
        presenter.workoutSession.exercises[0].sets.filter { $0.completedAt != nil }.count
    }

    /// The button already names the next set when the second tap lands.
    @Test("Test A Double Tap Logs One Set And Leaves The Rest Running")
    func testDoubleTap() throws {
        let (presenter, interactor) = try makeScreen()
        let now = Date()

        presenter.onPrimarySlotPressed(at: now)
        presenter.onPrimarySlotPressed(at: now.addingTimeInterval(0.1))
        presenter.onPrimarySlotPressed(at: now.addingTimeInterval(0.8))

        #expect(loggedCount(presenter) == 1)
        #expect(interactor.startedRests == [90])
        #expect(!interactor.didCancelRest)
        #expect(presenter.primarySlot == .log(exerciseId: "e1", setId: "s2"))
        #expect(presenter.primarySlotTitle == "Log Set 2")
    }

    /// Logging early is what ends a rest: after the last set none follows, so it is called off.
    @Test("Test Logging Before The Rest Is Over Logs The Set And Ends The Rest")
    func testLoggingEarly() throws {
        let (presenter, interactor) = try makeScreen()
        let now = Date()

        presenter.onPrimarySlotPressed(at: now)
        presenter.onPrimarySlotPressed(at: now.addingTimeInterval(1))

        #expect(loggedCount(presenter) == 2)
        #expect(interactor.didCancelRest)
        #expect(presenter.primarySlot == .finish)
        #expect(presenter.moment == .allDone)
    }

    /// Typing into the set changes the title, not the action, so it does not hold the button.
    @Test("Test The Same Action Reported Again Does Not Restart The Lockout")
    func testSameActionKeepsLockout() throws {
        let (presenter, _) = try makeScreen()
        presenter.onPrimarySlotChanged(presenter.primarySlot)
        presenter.workoutSession.exercises[0].sets[0].weightKg = 102.5
        presenter.onPrimarySlotChanged(presenter.primarySlot)

        presenter.onPrimarySlotPressed()

        #expect(loggedCount(presenter) == 1)
    }

    @Test("Test Paused, The Button And The Title Say So, And The Button Resumes")
    func testPaused() throws {
        let (presenter, interactor) = try makeScreen()
        presenter.onPauseResumePressed()

        #expect(presenter.primarySlot == .resume)
        #expect(presenter.primarySlotTitle == "Resume")
        #expect(presenter.clockText(at: Date()) == "Paused")

        presenter.onPrimarySlotPressed(at: Date().addingTimeInterval(1))

        #expect(interactor.isWorkoutActive)
        #expect(loggedCount(presenter) == 0)
        #expect(presenter.primarySlot == .log(exerciseId: "e1", setId: "s1"))
    }

    @Test("Test Gym Settings Is Offered Only With A Gym")
    func testGymSettingsNeedsAGym() throws {
        let (presenter, interactor) = try makeScreen()
        #expect(!presenter.hasGymProfile)

        interactor.favouriteGymProfile = GymProfileModel(id: "gym-1", authorId: "author-1", name: "Home Gym")

        #expect(presenter.hasGymProfile)
    }

    /// A first go at a weighted exercise has nothing to log until a weight is picked.
    @Test("Test A Set With No Weight Can't Be Logged Until One Is Picked")
    func testPickAWeightFirst() throws {
        let (presenter, _) = try makeScreen()
        presenter.workoutSession.exercises[0].sets[0].weightKg = nil
        #expect(presenter.primarySlotTitle == "Pick a Weight First")
        #expect(!presenter.isPrimarySlotEnabled)

        presenter.tapSlot()
        #expect(loggedCount(presenter) == 0)

        presenter.setFigure(.weight, to: 40)
        #expect(presenter.primarySlotTitle == "Log Set 1")
        presenter.tapSlot()
        #expect(loggedCount(presenter) == 1)
    }
}
