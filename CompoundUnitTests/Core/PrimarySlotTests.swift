//
//  PrimarySlotTests.swift
//  CompoundUnitTests
//

import Testing
import Foundation
@testable import Compound

/// `ActiveWorkout`'s rules for the button at the foot of the tracker: what it does, and when a tap
/// on it counts.
@MainActor
struct PrimarySlotTests {

    private let now = Date(timeIntervalSince1970: 1_000_000)

    private func action(
        hasNext: Bool = true,
        canFinish: Bool = false,
        isPaused: Bool = false,
        startsClock: Bool = false,
        holding: String? = nil
    ) -> ActiveWorkout.SlotAction? {
        ActiveWorkout.slotAction(
            next: hasNext ? (exerciseId: "e1", setId: "s1") : nil,
            canFinish: canFinish,
            isPaused: isPaused,
            startsClock: startsClock,
            holdingSetId: holding
        )
    }

    @Test("Test The Slot Logs The Next Set, Then Finishes")
    func testLogs() {
        #expect(action() == .log(exerciseId: "e1", setId: "s1"))
        #expect(action(hasNext: false, canFinish: true) == .finish)
        #expect(action(hasNext: false) == nil)
    }

    @Test("Test A Timed Set Starts Its Clock, And The Clock's Stop Logs It")
    func testHolds() {
        #expect(action(startsClock: true) == .startHold(exerciseId: "e1", setId: "s1"))
        #expect(action(startsClock: true, holding: "s1") == .stopHold(exerciseId: "e1", setId: "s1"))
        // A clock left running on another set is not this one's.
        #expect(action(startsClock: true, holding: "s9") == .startHold(exerciseId: "e1", setId: "s1"))
    }

    @Test("Test Paused, The Slot Resumes Whatever Else Is Going On")
    func testPausedResumes() {
        #expect(action(isPaused: true) == .resume)
        #expect(action(isPaused: true, startsClock: true, holding: "s1") == .resume)
        #expect(action(hasNext: false, canFinish: true, isPaused: true) == .resume)
    }

    @Test("Test A Tap Counts Only From 0.9 Seconds After A Log")
    func testLogLockout() {
        let accepts = { (after: TimeInterval) in
            ActiveWorkout.acceptsTap(lastLogAt: now, lastActionChangeAt: nil, now: now.addingTimeInterval(after))
        }
        #expect(!accepts(0))
        #expect(!accepts(0.89))
        #expect(accepts(0.91))
    }

    @Test("Test A Tap Counts Only From 0.4 Seconds After Another Change")
    func testTapLockout() {
        let accepts = { (after: TimeInterval) in
            ActiveWorkout.acceptsTap(lastLogAt: nil, lastActionChangeAt: now, now: now.addingTimeInterval(after))
        }
        #expect(ActiveWorkout.acceptsTap(lastLogAt: nil, lastActionChangeAt: nil, now: now))
        #expect(!accepts(0))
        #expect(!accepts(0.39))
        #expect(accepts(0.41))
    }
}
