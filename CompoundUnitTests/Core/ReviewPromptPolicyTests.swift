//
//  ReviewPromptPolicyTests.swift
//  CompoundUnitTests
//

import Foundation
import Testing
@testable import Compound

@MainActor
struct ReviewPromptPolicyTests {

    private let now = Date(timeIntervalSince1970: 1_800_000_000)

    private func session(isRestDay: Bool = false, setDone: Bool = true) -> WorkoutSessionModel {
        let set = WorkoutSetModel(id: "set", authorId: "me", index: 1, reps: 5, weightKg: 60, isWarmup: false, completedAt: setDone ? now : nil, dateCreated: now)
        return WorkoutSessionModel(
            id: UUID().uuidString,
            authorId: "me",
            name: "Push",
            dateCreated: now,
            endedAt: now,
            exercises: isRestDay ? [] : [WorkoutExerciseModel(id: "e", authorId: "me", templateId: "bench", name: "Bench", trackingMode: .weightReps, index: 1, sets: [set])],
            isRestDay: isRestDay
        )
    }

    private func freshStore() -> ReviewPromptStore {
        let name = "ReviewPromptPolicyTests-\(UUID().uuidString)"
        return ReviewPromptStore(defaults: UserDefaults(suiteName: name)!)
    }

    // MARK: Policy

    @Test("Test A Review Is Requested From The Third Session")
    func testAReviewIsRequestedFromTheThirdSession() {
        let results = (1...4).map {
            ReviewPromptPolicy.shouldRequestReview(completedSessions: $0, lastRequestedAt: .distantPast, now: now, isUITesting: false)
        }
        #expect(results == [false, false, true, true])
    }

    @Test("Test No Second Request Within 120 Days")
    func testNoSecondRequestWithin120Days() {
        let day: TimeInterval = 24 * 60 * 60
        let within = ReviewPromptPolicy.shouldRequestReview(completedSessions: 9, lastRequestedAt: now - 119 * day, now: now, isUITesting: false)
        let after = ReviewPromptPolicy.shouldRequestReview(completedSessions: 9, lastRequestedAt: now - 120 * day, now: now, isUITesting: false)
        #expect(!within)
        #expect(after)
    }

    @Test("Test Never Requested In UI Testing")
    func testNeverRequestedInUITesting() {
        #expect(!ReviewPromptPolicy.shouldRequestReview(completedSessions: 3, lastRequestedAt: .distantPast, now: now, isUITesting: true))
    }

    @Test("Test Only A Real Session Counts")
    func testOnlyARealSessionCounts() {
        #expect(ReviewPromptPolicy.counts(session()))
        #expect(!ReviewPromptPolicy.counts(session(isRestDay: true)))
        #expect(!ReviewPromptPolicy.counts(session(setDone: false)))
    }

    // MARK: Store

    @Test("Test The Store Counts Real Sessions And Asks On The Third")
    func testTheStoreCountsRealSessionsAndAsksOnTheThird() {
        let store = freshStore()
        let asks = [session(), session(isRestDay: true), session(), session()].map {
            store.recordFinishedSession($0, lastRequestedAt: .distantPast, now: now, isUITesting: false)
        }
        #expect(asks == [false, false, false, true])
        #expect(store.completedSessions == 3)
    }
}
