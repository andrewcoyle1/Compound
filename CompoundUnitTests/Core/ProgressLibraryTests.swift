//
//  ProgressLibraryTests.swift
//  CompoundUnitTests
//

import Testing
import Foundation
@testable import Compound

/// What Everything You Track puts first, in which order, and what it says is worth a look.
struct ProgressLibraryTests {
    private typealias Logs = ProgressLogs

    private func library(_ reader: ProgressReader, _ change: (inout ProgressLibrary.Inputs) -> Void = { _ in }) -> ProgressLibrary {
        var inputs = ProgressLibrary.Inputs()
        change(&inputs)
        return ProgressLibrary(reader: reader, tab: ProgressTab(reader: reader, goal: nil), inputs: inputs)
    }

    private func names(_ rows: [ProgressRow]) -> [String] { rows.map(\.name) }

    private func lift(_ id: String, _ weights: [Double], lastOn day: Int = 2) -> [WorkoutSessionModel] {
        Logs.weekly(id, weights, lastOn: day)
    }

    /// Three workouts at one weight, and three at another.
    private func lift(_ id: String, from first: Double, to last: Double) -> [WorkoutSessionModel] {
        lift(id, [first, first, first, last, last, last])
    }

    // MARK: - The order

    @Test("Test The Biggest Change Is First As A Share Of Where It Began")
    func testOrder() {
        var reader = Logs.reader()
        // 5 on 50 is more than 12 on 200, and a fall counts as much as a rise.
        reader.sessions = lift("squat", from: 200, to: 212) + lift("curl", from: 50, to: 55) + lift("press", from: 60, to: 50)
            + lift("row", from: 70, to: 71) + lift("dip", [40])
        let rows = library(reader).section(.training).rows
        #expect(names(rows) == ["Press", "Curl", "Squat", "Row", "Dip"])
        #expect(rows[3].change == .level)
        #expect(rows[4].change == .none(more: 5))
    }

    @Test("Test Everything With A Give Or Take Is Judged")
    func testVerdicts() {
        var reader = Logs.reader()
        reader.measurements = Logs.weighIns(from: 85.5, to: 82.4) + [Logs.waist(88, 30), Logs.waist(84, 2)]
        reader.measurements += [(40, 95.0), (2, 88.0)].map { daysAgo, bust in
            BodyMeasurementEntry(id: "bust-\(daysAgo)", authorId: "author-1", bustCircumference: bust, date: Logs.date(daysAgo))
        }
        reader.sessions = lift("bench", from: 80, to: 100)
        reader.expenditure = [Logs.estimate(2_500, 30), Logs.estimate(2_510, 1)]
        let library = library(reader)
        func change(_ group: ProgressLibrary.Group, _ metric: ProgressMetric) -> ProgressRow.Change? {
            library.section(group).rows.first { $0.subject == .metric(metric) }?.change
        }
        if case .real = change(.body, .weight) { } else { Issue.record("A weight that moved is a real change") }
        #expect(change(.food, .expenditure) == .level)
        #expect(change(.body, .tape(.waist)) == .real(-4))
        #expect(change(.body, .tape(.bust)) == .plain(-7))
        if case .real = change(.training, .lift("bench")) { } else { Issue.record("A lift that moved is a real change") }
    }

    @Test("Test What Has Nothing In The Range Sinks, The Latest First")
    func testStale() throws {
        var reader = Logs.reader()
        reader.sessions = lift("bench", [80, 82]) + lift("dip", [40], lastOn: 200) + lift("lunge", [40], lastOn: 120)
        reader.measurements = [Logs.neck(39, 150)]
        let library = library(reader)
        #expect(names(library.section(.training).rows) == ["Bench"])
        #expect(names(library.section(.training).stale) == ["Lunge", "Dip"])
        let neck = try #require(library.section(.body).stale.first)
        #expect(neck.figure == 39)
        #expect(neck.lastLogged == Logs.date(150))
    }

    @Test("Test A Hidden Weight's Place Says Nothing")
    func testHiddenWeight() {
        var reader = Logs.reader()
        reader.measurements = Logs.weighIns(from: 82.5, to: 82.4) + [Logs.waist(88, 30), Logs.waist(84, 2)]
        #expect(library(reader).section(.body).rows.first?.subject == .metric(.tape(.waist)))
        #expect(library(reader) { $0.isWeightHidden = true }.section(.body).rows.first?.subject == .metric(.weight))
    }

    // MARK: - Habits

    private func habit(_ weeksAgo: ClosedRange<Int>, aWeek: Int, then later: (ClosedRange<Int>, Int)? = nil) -> ProgressRow? {
        let calendar = Logs.calendar
        let now = Date()
        let thisWeek = calendar.dateInterval(of: .weekOfYear, for: now)?.start ?? now
        func entries(_ weeks: ClosedRange<Int>, _ count: Int) -> [BodyMeasurementEntry] {
            weeks.flatMap { week in
                (0..<count).compactMap { day in
                    calendar.date(byAdding: .day, value: day - 7 * week, to: thisWeek).map { start in
                        BodyMeasurementEntry(id: "\(week)-\(day)", authorId: "author-1", weightKg: 82, date: start.addingTimeInterval(43_200))
                    }
                }
            }
        }
        let log = HabitLog(
            sessions: [],
            measurements: entries(weeksAgo, aWeek) + (later.map { entries($0.0, $0.1) } ?? []),
            food: FoodDays(meals: []) { _ in 2_400 },
            workoutGoal: 0,
            now: now,
            calendar: calendar
        )
        return ProgressRow(.weighedIn, log: log, range: .fourWeeks, now: now, calendar: calendar)
    }

    @Test("Test A Habit Is Its Whole Weeks Against Those Before")
    func testHabit() throws {
        let row = try #require(habit(5...8, aWeek: 3, then: (1...4, 5)))
        #expect(row.figure == 5)
        #expect(row.change == .plain(2))
        #expect(row.points.count == 4)
        #expect(try #require(habit(1...8, aWeek: 4)).change == .same)
    }

    @Test("Test Weeks Before A Habit Began Are Not Counted As None")
    func testNewHabit() throws {
        let row = try #require(habit(1...2, aWeek: 4))
        #expect(row.figure == 4)
        #expect(row.change == .none(more: nil))
        // This week isn't over, and nothing else was ever logged.
        #expect(habit(0...0, aWeek: 1) == nil)
    }

    // MARK: - Worth a look

    private func record(_ reader: ProgressReader) -> ProgressSeries.Record? {
        for case .best(_, let record) in library(reader).findings { return record }
        return nil
    }

    @Test("Test A New Best Is News, And An Old Or An Early One Isn't")
    func testBest() throws {
        var reader = Logs.reader()
        reader.sessions = lift("bench", [80, 82, 81, 90])
        let found = try #require(record(reader))
        #expect(found.best.date == Logs.date(2))
        #expect(found.before.date == Logs.date(16))
        // Equalled and not beaten.
        reader.sessions = lift("bench", [80, 90, 81, 90])
        #expect(record(reader) == nil)
        reader.sessions = lift("bench", [80, 90])
        #expect(record(reader) == nil)
        reader.sessions = lift("bench", [80, 82, 81, 90], lastOn: 40)
        #expect(record(reader) == nil)
    }

    @Test("Test Short Muscles Are Those Trained This Week, After A First Week")
    func testMuscles() {
        var reader = Logs.reader()
        reader.sessions = lift("bench", [80, 80])
        let sets: [(Muscles, Double)] = [(.chest, 12), (.biceps, 6.5), (.calves, 0)]
        let loads = sets.map { MuscleLoad(muscle: $0.0, weekly: [$0.1]) }
        #expect(library(reader) { $0.muscles = loads }.findings == [.shortMuscles([.biceps])])
        reader.sessions = lift("bench", [80])
        #expect(library(reader) { $0.muscles = loads }.findings.isEmpty)
    }

    @Test("Test Protein Is Said When It Was Reached On Few Of The Days Known", arguments: [(2, 7, true), (5, 7, false), (1, 3, false), (2, 4, true)])
    func testProtein(_ reached: Int, _ logged: Int, _ isFound: Bool) {
        var reader = Logs.reader()
        reader.meals = (1...logged).map { Logs.meal(2_000, $0, protein: $0 <= reached ? 145 : 90) }
        let findings = library(reader) { $0.proteinTarget = { _ in 160 } }.findings
        #expect(!findings.isEmpty == isFound)
        for case .protein(let week) in findings {
            #expect(week.reached == reached)
            #expect(week.logged == logged)
            #expect(week.days.count == 7)
        }
        #expect(library(reader).findings.isEmpty)
    }

    @Test("Test Weight Is Left To The Tab, And Expenditure Waits Until It Moved")
    func testMoved() {
        var reader = Logs.reader()
        reader.measurements = Logs.weighIns(from: 85.5, to: 82.4)
        reader.expenditure = [Logs.estimate(2_500, 30), Logs.estimate(2_510, 1)]
        #expect(library(reader).findings.isEmpty)
        #expect(library(reader).looked == [.expenditure])
        // Enough to say so beside the figure, and too little to pick it out.
        reader.expenditure = [Logs.estimate(2_740, 30), Logs.estimate(2_500, 1)]
        #expect(reader.series(.expenditure).verdict == .moved)
        #expect(library(reader).findings.isEmpty)
        reader.expenditure = [Logs.estimate(2_900, 30), Logs.estimate(2_500, 1)]
        #expect(library(reader).findings.map(\.id) == ["moved-expenditure"])
    }

    @Test("Test One Place Goes To What Clearly Moved Most")
    func testMovedMost() {
        var reader = Logs.reader()
        reader.measurements = [Logs.waist(88, 30), Logs.waist(84, 2)]
        reader.sessions = lift("press", from: 60, to: 50) + lift("row", from: 70, to: 62)
        #expect(library(reader).findings.map(\.id) == ["moved-lift-press"])
        #expect(library(reader).looked == [.lifts, .tape])
        // A lift with a new best isn't said twice.
        reader.measurements = []
        reader.sessions = lift("bench", from: 80, to: 100)
        #expect(library(reader).findings.map(\.id) == ["best-lift-bench"])
        // 5% on a lift is a change, and not a clear one.
        reader.sessions = lift("press", from: 60, to: 57)
        #expect(reader.lift("press").verdict == .moved)
        #expect(library(reader).findings.isEmpty)
    }

    @Test("Test The First Days Have Nothing To Compare")
    func testFirstDays() {
        var reader = Logs.reader()
        reader.measurements = [Logs.weighIn(85, 1)]
        reader.sessions = lift("bench", [80])
        #expect(!library(reader).hasChanges)
        reader.measurements = [Logs.weighIn(85, 5), Logs.weighIn(85, 1)]
        #expect(library(reader).hasChanges)
    }
}
