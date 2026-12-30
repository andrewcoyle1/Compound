//
//  WorkoutFixTests.swift
//  CompoundUnitTests
//

import Foundation
import Testing
@testable import Compound

/// Putting a finished workout right: only what is touched changes.
@MainActor
struct WorkoutFixTests {

    private let start = Date(timeIntervalSince1970: 1_766_000_000)

    private func set(_ id: String, _ weight: Double, _ reps: Int, after seconds: Double, parent: String? = nil, isWarmup: Bool = false) -> WorkoutSetModel {
        WorkoutSetModel(
            id: id, authorId: "me", index: 1, reps: reps, weightKg: weight, parentSetId: parent, isWarmup: isWarmup,
            completedAt: start.addingTimeInterval(seconds), dateCreated: start
        )
    }

    private func exercise(_ id: String, sets: [WorkoutSetModel], templateId: String = "bench") -> WorkoutExerciseModel {
        WorkoutExerciseModel(id: id, authorId: "me", templateId: templateId, name: "Bench Press", trackingMode: .weightReps, index: 1, sets: sets)
    }

    private func session(_ exercises: [WorkoutExerciseModel], id: String = "s", minutes: Double = 42) -> WorkoutSessionModel {
        WorkoutSessionModel(
            id: id, authorId: "me", name: "Push", dateCreated: start, endedAt: start.addingTimeInterval(minutes * 60), exercises: exercises
        )
    }

    private var bench: WorkoutExerciseModel {
        exercise("e", sets: [set("a", 80, 8, after: 300), set("b", 80, 7, after: 600), set("c", 77.5, 8, after: 900)])
    }

    // MARK: - Sets

    @Test("Test A Fixed Set Changes Only Its Figures")
    func testAFixedSetChangesOnlyItsFigures() {
        var workout = session([bench])
        workout.likedByUserIds = ["friend"]
        var fixed = set("a", 80, 6, after: 9_999)
        fixed.isWarmup = true

        WorkoutFix.replacing(fixed, in: "e", of: &workout)

        #expect(workout.exercises[0].sets.map(\.reps) == [6, 7, 8])
        #expect(workout.exercises[0].sets[0].completedAt == start.addingTimeInterval(300))
        #expect(workout.exercises[0].sets[0].isWarmup == false)
        #expect(workout.likedByUserIds == ["friend"])
    }

    @Test("Test A Forgotten Set Is Like The Last One And Done When The Workout Ended")
    func testAForgottenSetIsLikeTheLastOneAndDoneWhenTheWorkoutEnded() throws {
        var workout = session([bench])
        let new = try #require(WorkoutFix.nextSet(of: bench, in: workout, id: "d"))

        WorkoutFix.adding(new, to: "e", of: &workout)

        #expect(new.weightKg == 77.5)
        #expect(new.reps == 8)
        #expect(new.completedAt == workout.endedAt)
        #expect(workout.exercises[0].sets.map(\.id) == ["a", "b", "c", "d"])
        #expect(workout.exercises[0].sets.map(\.index) == [1, 2, 3, 4])
    }

    @Test("Test A Removed Set Takes Its Drops And The Rest Are Numbered Again")
    func testARemovedSetTakesItsDropsAndTheRestAreNumberedAgain() {
        var workout = session([
            exercise("e", sets: [set("a", 80, 8, after: 300), set("a1", 60, 9, after: 320, parent: "a"), set("b", 80, 7, after: 600)])
        ])

        WorkoutFix.removing("a", from: "e", of: &workout)

        #expect(workout.exercises[0].sets.map(\.id) == ["b"])
        #expect(workout.exercises[0].sets.map(\.index) == [1])
    }

    @Test("Test An Exercise With No Set Left Goes")
    func testAnExerciseWithNoSetLeftGoes() {
        var workout = session([exercise("e", sets: [set("a", 80, 8, after: 300)]), exercise("f", sets: [set("b", 50, 8, after: 600)])])

        #expect(!WorkoutFix.isLastSet("a", of: workout))
        WorkoutFix.removing("a", from: "e", of: &workout)

        #expect(workout.exercises.map(\.id) == ["f"])
        #expect(workout.exercises.map(\.index) == [1])
        #expect(WorkoutFix.isLastSet("b", of: workout))
    }

    // MARK: - The clock

    @Test("Test A Clock Left Running Is Cut To The Last Set")
    func testAClockLeftRunningIsCutToTheLastSet() {
        #expect(WorkoutFix.durationToLastSet(session([bench], minutes: 372)) == 900)
        #expect(WorkoutFix.durationToLastSet(session([bench], minutes: 42)) == nil)
    }

    @Test("Test A Workout Can Not End After Now")
    func testAWorkoutCanNotEndAfterNow() {
        #expect(WorkoutFix.canStart(at: start, duration: 600, now: start.addingTimeInterval(600)))
        #expect(!WorkoutFix.canStart(at: start, duration: 601, now: start.addingTimeInterval(600)))
        #expect(!WorkoutFix.canStart(at: start, duration: 0, now: start.addingTimeInterval(600)))
    }

    @Test("Test A Dragged Workout Lands On Five Minutes And Never After Now")
    func testADraggedWorkoutLandsOnFiveMinutesAndNeverAfterNow() {
        let hour = WorkoutDayline.hourHeight
        let late = start.addingTimeInterval(86_400)

        let moved = WorkoutDayline.moved(start, by: hour, duration: 600, now: late)
        #expect(abs(moved.timeIntervalSince(start) - 3_600) <= 150)
        #expect(moved.timeIntervalSinceReferenceDate.truncatingRemainder(dividingBy: 300) == 0)
        #expect(WorkoutDayline.moved(start, by: 0, duration: 600, now: late) == start)
        #expect(WorkoutDayline.moved(start, by: hour * 5, duration: 600, now: start.addingTimeInterval(1_800)) == start.addingTimeInterval(1_200))
    }

    @Test("Test The Week Offered Never Runs Past Today")
    func testTheWeekOfferedNeverRunsPastToday() throws {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = try #require(TimeZone(identifier: "UTC"))
        let days = WorkoutDayline.days(around: start, now: start.addingTimeInterval(86_400), calendar: calendar)

        #expect(days.count == 7)
        #expect(days.last == calendar.startOfDay(for: start.addingTimeInterval(86_400)))
        #expect(days.contains(calendar.startOfDay(for: start)))
    }

    // MARK: - Going back

    @Test("Test Putting It Back Keeps A Like That Came In Since")
    func testPuttingItBackKeepsALikeThatCameInSince() {
        let before = session([bench])
        var after = before
        WorkoutFix.replacing(set("a", 60, 6, after: 300), in: "e", of: &after)
        after.updateDuration(600)
        after.likedByUserIds = ["friend"]

        WorkoutFix.puttingBack(before, in: &after)

        #expect(after.exercises == before.exercises)
        #expect(after.endedAt == before.endedAt)
        #expect(after.likedByUserIds == ["friend"])
    }

    // MARK: - The best

    private func change(to reps: Int, weight: Double = 80, history: [WorkoutSessionModel] = []) -> WorkoutBestChange? {
        let before = session([bench])
        var after = before
        WorkoutFix.replacing(set("a", weight, reps, after: 300), in: "e", of: &after)
        return WorkoutBestChange.make(of: bench, before: before, after: after, history: history + [before], unit: .kilograms)
    }

    @Test("Test The Best Falls Back To The Next Set Down")
    func testTheBestFallsBackToTheNextSetDown() {
        #expect(change(to: 6) == .falls("80 kg × 7"))
    }

    @Test("Test The Best Stays When Another Workout Holds It")
    func testTheBestStaysWhenAnotherWorkoutHoldsIt() {
        let other = session([exercise("x", sets: [set("z", 90, 5, after: 300)])], id: "other")
        #expect(change(to: 6, history: [other]) == .stays("90 kg × 5"))
    }

    @Test("Test A Heavier Set Is A New Best")
    func testAHeavierSetIsANewBest() {
        #expect(change(to: 8, weight: 82.5) == .rises("82.5 kg × 8"))
    }

    @Test("Test Ten Times The Weight Looks Like A Slip")
    func testTenTimesTheWeightLooksLikeASlip() {
        let workout = session([bench])
        let history = [session([exercise("x", sets: [set("z", 82.5, 5, after: 300)])], id: "other")]
        let slip = { (weight: Double) in
            WorkoutBestChange.looksLikeASlip(set("a", weight, 8, after: 300), of: bench, in: workout, history: history)
        }

        #expect(slip(800))
        #expect(!slip(85))
    }

    // MARK: - One never logged

    @Test("Test A Missed Workout Has Its Own Ids And Is Done On Its Day")
    func testAMissedWorkoutHasItsOwnIdsAndIsDoneOnItsDay() {
        var last = session([
            exercise("e", sets: [set("a", 80, 8, after: 300), set("a1", 60, 9, after: 320, parent: "a")])
        ])
        last.likedByUserIds = ["friend"]
        last.stravaActivityId = 7
        let day = start.addingTimeInterval(-3 * 86_400)

        let missed = WorkoutFix.missed(like: last, at: day, isFilled: true)

        #expect(missed.id != last.id)
        #expect(missed.dateCreated == day)
        #expect(missed.endedAt == day.addingTimeInterval(42 * 60))
        #expect(missed.likedByUserIds.isEmpty)
        #expect(missed.stravaActivityId == nil)
        let sets = missed.exercises.flatMap(\.sets)
        #expect(Set(sets.map(\.id)).isDisjoint(with: ["a", "a1"]))
        #expect(sets.last?.parentSetId == sets.first?.id)
        #expect(sets.first?.completedAt == day.addingTimeInterval(300))
        #expect(WorkoutFix.missed(like: last, at: day, isFilled: false).exercises.isEmpty)
    }
}
