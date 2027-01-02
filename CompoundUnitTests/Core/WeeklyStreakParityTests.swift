//
//  WeeklyStreakParityTests.swift
//  CompoundUnitTests
//
//  The weekly streak and its spare weeks against `contracts/fixtures/weekly-streak-parity.json`, which
//  `maths/` checks too. `maths/src/weeklyStreak.ts` is the reference: never change the file to suit this side.
//

import Testing
import Foundation
@testable import Compound

@MainActor
struct WeeklyStreakParityTests {

    private struct Fixture: Decodable { let cases: [Case] }

    private struct Case: Decodable {
        let name: String
        let goal: Int
        /// Oldest first; the last is the week of `now`. A week's sessions are on its first days.
        let sessionsByWeek: [Int]
        /// In days from the first of this week.
        let breaks: [Break]?
        let expected: Expected
    }

    private struct Break: Decodable {
        let fromDay: Int
        let untilDay: Int
    }

    private struct Expected: Decodable, Equatable {
        let weeks: Int
        let best: Int
        let spares: Int
        let filledWeeksAgo: [Int]
        let earnedSpare: Bool
        let weeksToNextSpare: Int?
        let endedLastWeek: Int
    }

    private static let calendar: Calendar = {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(identifier: "UTC") ?? .current
        calendar.firstWeekday = 2
        return calendar
    }()

    @Test("Test The Weekly Streak Matches The Shared Maths")
    func testFixture() throws {
        let url = URL(fileURLWithPath: #filePath)
            .deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent()
            .appendingPathComponent("contracts/fixtures/weekly-streak-parity.json")
        let cases = try JSONDecoder().decode(Fixture.self, from: try Data(contentsOf: url)).cases
        #expect(!cases.isEmpty)
        // Sunday, so this week's sessions have all happened.
        let now = try #require(Self.calendar.date(from: DateComponents(year: 2026, month: 3, day: 15, hour: 20)))
        let thisWeek = try #require(Self.calendar.dateInterval(of: .weekOfYear, for: now)?.start)

        func day(_ days: Int) throws -> Date { try #require(Self.calendar.date(byAdding: .day, value: days, to: thisWeek)) }

        for item in cases {
            let streak = WeeklyStreak.make(
                sessions: try Self.sessions(item.sessionsByWeek, thisWeek: thisWeek),
                userId: "me",
                goal: item.goal,
                breaks: try (item.breaks ?? []).map { TrainingBreak(from: try day($0.fromDay), until: try day($0.untilDay)) },
                now: now,
                calendar: Self.calendar
            )
            let answer = Expected(
                weeks: streak.weeks,
                best: streak.best,
                spares: streak.spares,
                filledWeeksAgo: streak.filledWeeks.map { Int((thisWeek.timeIntervalSince($0) / 604_800).rounded()) },
                earnedSpare: streak.earnedSpare,
                weeksToNextSpare: streak.weeksToNextSpare,
                endedLastWeek: streak.endedLastWeek
            )
            #expect(answer == item.expected, "\(item.name)")
        }
    }

    private static func sessions(_ byWeek: [Int], thisWeek: Date) throws -> [WorkoutSessionModel] {
        try byWeek.enumerated().flatMap { index, count in
            try (0..<count).map { day in
                let daysFromThisWeek = (index - byWeek.count + 1) * 7 + day
                let start = try #require(calendar.date(byAdding: DateComponents(day: daysFromThisWeek, hour: 9), to: thisWeek))
                return WorkoutSessionModel(
                    id: "\(index)-\(day)", authorId: "me", name: "Session", dateCreated: start,
                    endedAt: start.addingTimeInterval(3_600), exercises: []
                )
            }
        }
    }
}
