//
//  CircleWeekTests.swift
//  CompoundUnitTests
//

import Testing
import Foundation
@testable import Compound

/// The circle's week: bucketing, goals, ranking and the Monday recap. A fixed Monday-start
/// calendar in UTC so the week boundaries do not depend on the machine running the tests.
@MainActor
struct CircleWeekTests {

    private let calendar: Calendar = {
        var calendar = Calendar(identifier: .gregorian)
        calendar.firstWeekday = 2
        calendar.timeZone = TimeZone(identifier: "UTC") ?? .current
        return calendar
    }()

    private func date(_ year: Int, _ month: Int, _ day: Int, hour: Int = 12) -> Date {
        calendar.date(from: DateComponents(year: year, month: month, day: day, hour: hour)) ?? .distantPast
    }

    private func session(_ id: String, _ author: String, _ date: Date, volume: Double = 0) -> WorkoutSessionModel {
        let sets = volume > 0
            ? [WorkoutSetModel(id: "\(id)-set", authorId: author, index: 1, reps: 1, weightKg: volume, isWarmup: false, completedAt: date, dateCreated: date)]
            : []
        let exercises = sets.isEmpty
            ? []
            : [WorkoutExerciseModel(id: "\(id)-ex", authorId: author, templateId: "bench", name: "Bench", trackingMode: .weightReps, index: 1, sets: sets)]
        return DashboardFixture.session(id: id, author: author, on: date, exercises: exercises)
    }

    private func count(_ author: String, inWeekOf date: Date, _ sessions: [WorkoutSessionModel]) -> Int {
        CircleWeek.sessionCount(of: author, inWeekOf: date, sessions: sessions, calendar: calendar)
    }

    // MARK: Bucketing

    /// Sunday 8 March 2026 closes one week and Monday 9 March opens the next.
    @Test("Test Sunday And Monday Fall In Different Weeks")
    func testSundayAndMondayFallInDifferentWeeks() {
        let sessions = [
            session("mon", "me", date(2026, 3, 2)),
            session("sun", "me", date(2026, 3, 8, hour: 23)),
            session("nextMon", "me", date(2026, 3, 9, hour: 0))
        ]
        #expect(count("me", inWeekOf: date(2026, 3, 8), sessions) == 2)
        #expect(count("me", inWeekOf: date(2026, 3, 9), sessions) == 1)
    }

    /// Monday 29 December 2025 to Sunday 4 January 2026 is one week, across the year change.
    @Test("Test A Week Spanning New Year Is One Week")
    func testAWeekSpanningNewYearIsOneWeek() {
        let sessions = [
            session("a", "me", date(2025, 12, 29)),
            session("b", "me", date(2025, 12, 31)),
            session("c", "me", date(2026, 1, 1)),
            session("d", "me", date(2026, 1, 4)),
            session("e", "me", date(2026, 1, 5))
        ]
        #expect(count("me", inWeekOf: date(2026, 1, 2), sessions) == 4)
        #expect(count("me", inWeekOf: date(2025, 12, 28), sessions) == 0)
    }

    /// Only the author's finished, non-rest sessions count, as on the feed.
    @Test("Test Only Finished Non Rest Sessions By The Author Count")
    func testOnlyFinishedNonRestSessionsByTheAuthorCount() {
        let day = date(2026, 3, 4)
        let sessions = [
            session("mine", "me", day),
            DashboardFixture.session(id: "rest", author: "me", on: day, isRestDay: true),
            DashboardFixture.session(id: "open", author: "me", on: day, finished: false),
            session("theirs", "amy", day)
        ]
        #expect(count("me", inWeekOf: day, sessions) == 1)
    }

    // MARK: Goals

    @Test("Test An Unset Goal Reads As Three And A Stored One Is Clamped")
    func testAnUnsetGoalReadsAsThreeAndAStoredOneIsClamped() {
        #expect(CircleWeek.goal(for: UserModel(userId: "a")) == 3)
        #expect(CircleWeek.goal(for: UserModel(userId: "a", weeklySessionGoal: 5)) == 5)
        #expect(CircleWeek.goal(for: UserModel(userId: "a", weeklySessionGoal: 0)) == 1)
        #expect(CircleWeek.goal(for: UserModel(userId: "a", weeklySessionGoal: 12)) == 7)
    }

    @Test("Test Progress Is Clamped Between Empty And Full")
    func testProgressIsClampedBetweenEmptyAndFull() {
        #expect(CircleWeek.progress(sessions: 0, goal: 3) == 0)
        #expect(CircleWeek.progress(sessions: 3, goal: 4) == 0.75)
        #expect(CircleWeek.progress(sessions: 6, goal: 3) == 1)
    }

    /// A set planned but never done lifted nothing, so it adds no volume.
    @Test("Test Volume Counts Only Completed Working Sets")
    func testVolumeCountsOnlyCompletedWorkingSets() {
        let day = date(2026, 3, 4)
        let sets = [
            WorkoutSetModel(id: "done", authorId: "amy", index: 1, reps: 5, weightKg: 100, isWarmup: false, completedAt: day, dateCreated: day),
            WorkoutSetModel(id: "skipped", authorId: "amy", index: 2, reps: 5, weightKg: 100, isWarmup: false, dateCreated: day),
            WorkoutSetModel(id: "warm", authorId: "amy", index: 0, reps: 5, weightKg: 50, isWarmup: true, completedAt: day, dateCreated: day)
        ]
        let exercise = WorkoutExerciseModel(id: "ex", authorId: "amy", templateId: "bench", name: "Bench", trackingMode: .weightReps, index: 1, sets: sets)
        let sessions = [DashboardFixture.session(id: "a1", author: "amy", on: day, exercises: [exercise])]

        #expect(CircleWeek.volumeKg(of: "amy", inWeekOf: day, sessions: sessions, calendar: calendar) == 500)
    }
}
