//
//  AfterWorkoutTests.swift
//  CompoundUnitTests
//

import Foundation
import Testing
@testable import Compound

/// What a finished workout did to the week, and what last week left to say.
struct AfterWorkoutTests {

    private static let calendar: Calendar = {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = .gmt
        calendar.firstWeekday = 2
        return calendar
    }()

    /// Wednesday, December 30, 2026.
    private static let now = Date(timeIntervalSince1970: 1_798_632_000)

    private func workout(daysAgo: Double, isShort: Bool = false) -> WorkoutSessionModel {
        let date = Self.now.addingTimeInterval(-daysAgo * 86_400)
        var session = WorkoutSessionModel(
            id: "\(daysAgo)", authorId: "me", name: "Push", dateCreated: date, endedAt: date.addingTimeInterval(600), exercises: []
        )
        session.isShort = isShort ? true : nil
        return session
    }

    /// Two a week for `count` weeks before this one.
    private func weeks(_ count: Int) -> [WorkoutSessionModel] {
        (0..<count).flatMap { [workout(daysAgo: Double($0 * 7 + 7)), workout(daysAgo: Double($0 * 7 + 8))] }
    }

    private func after(_ session: WorkoutSessionModel, _ sessions: [WorkoutSessionModel]) -> AfterWorkout? {
        AfterWorkout(session: session, sessions: sessions, goal: 2, identity: nil, now: Self.now, calendar: Self.calendar)
    }

    @Test("The plate goes on the bar, small for a short one")
    func bar() throws {
        let after = try #require(after(workout(daysAgo: 0, isShort: true), []))
        #expect(after.steps == [.bar])
        #expect(after.plates == [WeekPlateBar.Plate(isShort: true, isNew: true)])
    }

    @Test("The one that gets to the goal finishes the week, whether or not it is saved yet")
    func week() throws {
        let last = workout(daysAgo: 0)
        #expect(after(last, [workout(daysAgo: 1)])?.steps == [.bar, .week])
        #expect(after(last, [workout(daysAgo: 1), last])?.steps == [.bar, .week])
        // One over is one more plate.
        #expect(after(last, [workout(daysAgo: 1), workout(daysAgo: 2)])?.steps == [.bar])
        #expect(after(last, [workout(daysAgo: 1)])?.fillsWeek == true)
        #expect(after(last, [workout(daysAgo: 1), workout(daysAgo: 2)])?.fillsWeek == false)
    }

    @Test("The fourth week brings a spare and a milestone")
    func spare() throws {
        let after = try #require(after(workout(daysAgo: 0), weeks(3) + [workout(daysAgo: 1)]))
        #expect(after.steps == [.bar, .week, .spare, .milestone(Milestone(kind: .weeks, count: 4, isEarned: true))])
        #expect(after.streak.spares == 1)
    }

    @Test("A workout from another week has no bar")
    func old() {
        #expect(after(workout(daysAgo: 9), []) == nil)
    }

    private func note(_ sessions: [WorkoutSessionModel]) -> WeekNote? {
        let streak = WeeklyStreak.make(sessions: sessions, userId: "me", goal: 2, now: Self.now, calendar: Self.calendar)
        return WeekNote(streak: streak, now: Self.now, calendar: Self.calendar)
    }

    /// Last week had one of two.
    private func shortLastWeek(after count: Int) -> [WorkoutSessionModel] {
        weeks(count + 1).filter { $0.id != "7.0" }
    }

    @Test("A short week is told once it is over: filled, or ended")
    func weekNote() {
        #expect(note(shortLastWeek(after: 4))?.ending == .filled(run: 4, spares: 0, nextSpareAt: 8))
        #expect(note(shortLastWeek(after: 3))?.ending == .ended(run: 3))
        // One week is no run to speak of, a full week needs no note, and a workout this week moves on.
        #expect(note(shortLastWeek(after: 1)) == nil)
        #expect(note(weeks(4)) == nil)
        #expect(note(shortLastWeek(after: 4) + [workout(daysAgo: 0)]) == nil)
    }

    // MARK: - Ten minutes

    private func exercise(_ id: String, index: Int, sets: Int) -> WorkoutExerciseModel {
        WorkoutExerciseModel(
            id: UUID().uuidString, authorId: "me", templateId: id, name: id, trackingMode: .weightReps, index: index,
            sets: (1...sets).map {
                WorkoutSetModel(id: UUID().uuidString, authorId: "me", index: $0, reps: 8, weightKg: 60, isWarmup: $0 == 1, dateCreated: Self.now)
            }
        )
    }

    private var planned: WorkoutSessionModel {
        WorkoutSessionModel(
            id: "s", authorId: "me", name: "Push", dateCreated: Self.now,
            exercises: ["a", "b", "c", "d", "e"].enumerated().map { exercise($1, index: $0 + 1, sets: 4) }
        )
    }

    @Test("Ten minutes is one working set of four exercises, and the rest comes back after it")
    func short() throws {
        var session = planned
        session.keepShortSets()
        #expect(session.isShort == true)
        #expect(session.exercises.map(\.templateId) == ["a", "b", "c", "d"])
        #expect(session.exercises.allSatisfy { $0.sets.count == 2 })
        let done = session.exercises[0].sets.map(\.id)

        let rest = try #require(RestOfWorkout(of: session, planned: planned, wholeDuration: 3_000))
        #expect(rest.sets == 11)
        #expect(rest.minutes == 35)

        session.addBack(rest.planned)
        #expect(session.isShort == nil)
        #expect(session.exercises.map(\.templateId) == ["a", "b", "c", "d", "e"])
        #expect(session.exercises.map(\.sets.count) == [4, 4, 4, 4, 4])
        #expect(session.exercises[0].sets.prefix(2).map(\.id) == done)
        #expect(session.exercises[0].sets.map(\.index) == [1, 2, 3, 4])
        #expect(RestOfWorkout(of: session, planned: planned, wholeDuration: 3_000) == nil)
    }
}
