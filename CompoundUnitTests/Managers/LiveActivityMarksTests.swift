//
//  LiveActivityMarksTests.swift
//  CompoundUnitTests
//
//  The Live Activity's segmented bar, its clock and the island's short label.
//

import Foundation
import Testing
@testable import Compound

struct LiveActivityMarksTests {

    @Test("Test Every Working Set Has A Mark, And Each Exercise Opens A Group")
    func testEveryWorkingSetHasAMark() throws {
        let marks = try #require(LiveActivityMarks(groups: [SetGroup(total: 3, completed: 3), SetGroup(total: 2, completed: 1)])).marks

        #expect(marks.map(\.done) == [1, 1, 1, 1, 0])
        #expect(marks.map(\.opensExercise) == [false, false, false, true, false])
    }

    /// An exercise skipped for now stays empty where it is, rather than the bar filling from the left.
    @Test("Test A Skipped Exercise Stays Empty In Its Place")
    func testASkippedExerciseStaysEmptyInItsPlace() throws {
        let marks = try #require(LiveActivityMarks(groups: [SetGroup(total: 2, completed: 0), SetGroup(total: 2, completed: 2)])).marks
        #expect(marks.map(\.done) == [0, 0, 1, 1])
    }

    @Test("Test The Set Under Way Is Split Into Its Pieces")
    func testTheSetUnderWayIsSplitIntoItsPieces() throws {
        let marks = try #require(LiveActivityMarks(
            groups: [SetGroup(total: 2, completed: 1), SetGroup(total: 2, completed: 1)],
            underWay: 1,
            piece: SetPiece(index: 2, count: 3, isDrop: true)
        )).marks

        #expect(marks.map(\.pieces) == [1, 1, 1, 3])
        #expect(marks.map(\.done) == [1, 0, 1, 1])
    }

    @Test("Test Nothing To Count Or Too Much To Draw Has No Marks")
    func testNothingToCountOrTooMuchToDrawHasNoMarks() {
        #expect(LiveActivityMarks(groups: []) == nil)
        #expect(LiveActivityMarks(groups: [SetGroup(total: 0, completed: 0)]) == nil)
        #expect(LiveActivityMarks(groups: [SetGroup(total: LiveActivityMarks.most + 1, completed: 0)]) == nil)
    }

    /// An exercise with only warm-ups has no mark, and does not leave a gap for one.
    @Test("Test An Exercise With No Working Sets Is Left Out")
    func testAnExerciseWithNoWorkingSetsIsLeftOut() throws {
        let marks = try #require(LiveActivityMarks(groups: [SetGroup(total: 0, completed: 0), SetGroup(total: 1, completed: 0)])).marks
        #expect(marks.map(\.opensExercise) == [false])
    }

    @Test("Test The Island's Label Leaves Out The Unit Only For A Weight And Reps")
    func testTheIslandsLabelLeavesOutTheUnit() {
        #expect(LiveActivitySetTarget(weightKg: 60, reps: 10).compactLabel(weightUnit: .kilograms) == "60 × 10")
        #expect(LiveActivitySetTarget(weightKg: 60, reps: 10).compactLabel(weightUnit: .pounds) == "\(132.3.formatted()) × 10")
        #expect(LiveActivitySetTarget(reps: 12).compactLabel(weightUnit: .kilograms) == "12")
        #expect(LiveActivitySetTarget(durationSec: 90).compactLabel(weightUnit: .kilograms) == "1:30")
    }
}

#if canImport(ActivityKit) && !targetEnvironment(macCatalyst)
@MainActor
struct LiveActivityClockTests {

    private static let start = Date(timeIntervalSince1970: 1_772_000_000)

    private func session() -> WorkoutSessionModel {
        func set(_ id: String, done: Bool) -> WorkoutSetModel {
            WorkoutSetModel(
                id: id, authorId: "a", index: 1, reps: 10, weightKg: 60, isWarmup: false,
                completedAt: done ? Self.start.addingTimeInterval(60) : nil, dateCreated: Self.start
            )
        }
        func exercise(_ id: String, _ sets: [WorkoutSetModel]) -> WorkoutExerciseModel {
            WorkoutExerciseModel(id: id, authorId: "a", templateId: id, name: id, trackingMode: .weightReps, index: 1, sets: sets)
        }
        return WorkoutSessionModel(id: "s", authorId: "a", name: "Pull", dateCreated: Self.start, exercises: [
            exercise("row", [set("1", done: true), set("2", done: false)]),
            exercise("curl", [set("3", done: false)])
        ])
    }

    private func state(paused: TimeInterval = 0, restEndsAt: Date? = nil) -> WorkoutActivityAttributes.ContentState {
        LiveActivityManager(
            logger: LogManager(services: []),
            activityLookup: { _ in nil },
            pausedDuration: { paused },
            restStartedAt: { Self.start.addingTimeInterval(60) }
        ).makeContentState(session: session(), isActive: true, currentExerciseIndex: 0, restEndsAt: restEndsAt)
    }

    @Test("Test The Clock Leaves Out The Time Spent Paused")
    func testTheClockLeavesOutTheTimeSpentPaused() {
        #expect(state().clockStartsAt == Self.start)
        #expect(state(paused: 90).clockStartsAt == Self.start.addingTimeInterval(90))
    }

    @Test("Test The State Carries The Weight Lifted And Each Exercise's Sets")
    func testTheStateCarriesTheWeightLiftedAndEachExercisesSets() {
        #expect(state().volumeKg == 600)
        #expect(state().setGroups == [SetGroup(total: 2, completed: 1), SetGroup(total: 1, completed: 0)])
    }

    @Test("Test A Rest Says When It Began, And Only A Rest Does")
    func testARestSaysWhenItBegan() {
        #expect(state().restStartedAt == nil)
        #expect(state(restEndsAt: .distantFuture).restStartedAt == Self.start.addingTimeInterval(60))
    }

    /// A state encoded by the version before is read by this one after an update mid-workout.
    @Test("Test A State Without The New Fields Still Decodes")
    func testAStateWithoutTheNewFieldsStillDecodes() throws {
        let encoded = try JSONEncoder().encode(state())
        var fields = try #require(JSONSerialization.jsonObject(with: encoded) as? [String: Any])
        for key in ["startedAt", "pausedSeconds", "restStartedAt", "volumeKg", "setGroups"] { fields[key] = nil }

        let old = try JSONDecoder().decode(
            WorkoutActivityAttributes.ContentState.self,
            from: JSONSerialization.data(withJSONObject: fields)
        )

        #expect(old.clockStartsAt == nil)
        #expect(LiveActivityMarks(state: old)?.marks.count == 3)
    }
}
#endif
