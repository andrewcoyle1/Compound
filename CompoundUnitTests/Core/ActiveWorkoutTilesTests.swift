//
//  ActiveWorkoutTilesTests.swift
//  CompoundUnitTests
//

import Testing
import Foundation
@testable import Compound

/// The sets across the top of the tracker, what the button says, and a set moved to the exercise
/// it was really done on.
@MainActor
struct ActiveWorkoutTilesTests {

    private let start = Date(timeIntervalSince1970: 1_000_000)

    private func set(
        _ id: String,
        weight: Double? = 60,
        reps: Int? = 10,
        kind: SetKind = .standard,
        parent: String? = nil,
        side: SetSide? = nil,
        warmup: Bool = false,
        logged: Bool = false
    ) -> WorkoutSetModel {
        WorkoutSetModel(
            id: id, authorId: "author-1", index: 1, reps: reps, weightKg: weight, side: side, kind: kind,
            parentSetId: parent, isWarmup: warmup, completedAt: logged ? start : nil, dateCreated: start
        )
    }

    private func exercise(_ id: String, _ sets: [WorkoutSetModel], mode: TrackingMode = .weightReps, group: String? = nil) -> WorkoutExerciseModel {
        WorkoutExerciseModel(
            id: id, authorId: "author-1", templateId: "t-\(id)", name: "Exercise \(id)", trackingMode: mode,
            index: 1, sets: sets, supersetGroupId: group
        )
    }

    private func tiles(_ members: [WorkoutExerciseModel], now: String?) -> [SetTile] {
        ActiveWorkout.tiles(for: members, nowId: now) { ExerciseUnitPreference(exerciseModelId: $0.templateId) }
    }

    // MARK: - Tiles

    @Test func eachSetIsATileWithItsStateAndNumber() {
        let tiles = tiles([exercise("a", [set("w", warmup: true, logged: true), set("1", logged: true), set("2"), set("3", reps: nil)])], now: "2")

        #expect(tiles.map(\.label) == ["W", "1", "2", "3"])
        #expect(tiles.map(\.state) == [.done, .done, .now, .upcoming])
        #expect(tiles.map(\.isWarmup) == [true, false, false, false])
        #expect(tiles.map(\.figure) == ["10", "10", "10", nil])
        #expect(tiles[1].spoken.hasPrefix("Set 1, logged"), "\(tiles[1].spoken)")
    }

    /// A set being fixed is the one marked, logged or not.
    @Test func aLoggedSetBeingFixedIsNow() {
        let tiles = tiles([exercise("a", [set("1", logged: true), set("2")])], now: "1")
        #expect(tiles.map(\.state) == [.now, .upcoming])
    }

    @Test func aMiniSetAddsAndADropIsNamed() {
        let tiles = tiles([exercise("a", [
            set("1"), set("1b", reps: 5, parent: "1"), set("2"), set("2b", weight: 45, kind: .drop, parent: "2")
        ])], now: nil)

        #expect(tiles.map(\.label) == ["1", nil, "2", "Drop"])
        #expect(tiles.map(\.figure) == ["10", "+5", "10", "10"])
        #expect(tiles[1].detail == nil)
    }

    /// The unit goes once the tiles have to scroll.
    @Test func aLongExerciseLeavesTheUnitOut() {
        let short = tiles([exercise("a", [set("1")])], now: nil)
        let long = tiles([exercise("a", (1...6).map { set("\($0)") })], now: nil)
        #expect(short[0].detail?.contains("kg") == true)
        #expect(long[0].detail == "60")
    }

    // MARK: - The button's next set

    @Test func theNextSetIsOnTheNextExerciseOnceThisOneIsDone() throws {
        let exercises = [exercise("a", [set("a1", logged: true)]), exercise("b", [set("b1"), set("b2")])]

        let next = try #require(ActiveWorkout.nextLog(in: exercises, currentExerciseId: "a"))

        #expect(next.exerciseId == "b")
        #expect(next.setId == "b1")
        #expect(ActiveWorkout.logButtonTitle(for: exercises[1].sets[0], in: exercises[1], exercises: exercises, openExerciseId: "a") == "Log Set 1 of Exercise b")
        #expect(ActiveWorkout.logButtonTitle(for: exercises[1].sets[0], in: exercises[1], exercises: exercises, openExerciseId: "b") == "Log Set 1")
    }

    @Test func whatFollowsASupersetSetIsItsPartners() throws {
        let exercises = [
            exercise("a", [set("a1"), set("a2")], group: "g"),
            exercise("b", [set("b1"), set("b2")], group: "g")
        ]
        #expect(ActiveWorkout.setAfter("a1", in: exercises)?.setId == "b1")
        #expect(ActiveWorkout.setAfter("missing", in: exercises) == nil)
    }

    @Test func nothingFollowsTheLastSet() {
        #expect(ActiveWorkout.setAfter("a1", in: [exercise("a", [set("a1")])]) == nil)
        #expect(ActiveWorkout.nextLog(in: [exercise("a", [set("a1", logged: true)])], currentExerciseId: "a") == nil)
    }

    @Test func aLeftAndRightPairCountsOnceAndMiniSetsNotAtAll() {
        let sets = [set("1", logged: true), set("2l", side: .left), set("2r", side: .right), set("3"), set("3b", parent: "3")]
        #expect(ActiveWorkout.setsLeft(in: [exercise("a", sets)]) == 2)
    }

    /// What is left and what was done are counted the same way.
    @Test func warmUpsAreNotAmongTheSetsLeft() {
        #expect(ActiveWorkout.setsLeft(in: [exercise("a", [set("w", warmup: true), set("1")])]) == 1)
    }

    @Test func aWarmUpInASupersetSaysWhoseItIsAndThatItIsOne() {
        let members = [exercise("a", [set("w", warmup: true), set("1")], group: "g"), exercise("b", [set("b1")], group: "g")]
        let tiles = tiles(members, now: nil)
        #expect(tiles.first { $0.id == "w" }?.label == "A·W")
        #expect(tiles.first { $0.id == "1" }?.label == "A")
    }

    // MARK: - Moving a set

    /// It goes after what is logged there and takes an open set's place, so nothing is lost and the
    /// workout stays as long.
    @Test func aMovedSetTakesAnOpenSetsPlace() throws {
        let exercises = [
            exercise("a", [set("a1", weight: 80, logged: true), set("a2")]),
            exercise("b", [set("b1", logged: true), set("b2"), set("b3")])
        ]

        let moved = try #require(ActiveWorkout.moving(setId: "a1", to: "b", in: exercises))

        #expect(moved[0].sets.map(\.id) == ["a2"])
        #expect(moved[1].sets.map(\.id) == ["b1", "a1", "b3"])
        #expect(moved[1].sets.map(\.index) == [1, 2, 3])
        #expect(moved[1].sets[1].weightKg == 80)
        #expect(moved[1].sets[1].completedAt == start)
    }

    @Test func aSetMovesWithItsMiniSets() throws {
        let exercises = [
            exercise("a", [set("a1", logged: true), set("a1b", parent: "a1", logged: true)]),
            exercise("b", [set("b1")])
        ]
        let moved = try #require(ActiveWorkout.moving(setId: "a1", to: "b", in: exercises))
        #expect(moved[1].sets.map(\.id) == ["a1", "a1b"])
        #expect(moved[1].sets[1].parentSetId == "a1")
    }

    @Test func aSetDoesNotMoveToAnExerciseMeasuredAnotherWayOrBeforeItIsLogged() {
        let exercises = [exercise("a", [set("a1", logged: true), set("a2")]), exercise("b", [set("b1")]), exercise("c", [set("c1")], mode: .timeOnly)]
        #expect(ActiveWorkout.moving(setId: "a1", to: "c", in: exercises) == nil)
        #expect(ActiveWorkout.moving(setId: "a1", to: "a", in: exercises) == nil)
        #expect(ActiveWorkout.moving(setId: "a2", to: "b", in: exercises) == nil)
        #expect(ActiveWorkout.canTakeSet(from: exercises[0], exercises[1]))
        #expect(!ActiveWorkout.canTakeSet(from: exercises[0], exercises[2]))
    }
}
