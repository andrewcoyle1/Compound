//
//  DailyFiguresTests.swift
//  CompoundUnitTests
//

import Foundation
import Testing
@testable import Compound

struct DailyFiguresTests {

    private let calendar = Calendar(identifier: .gregorian)
    private let now = Date(timeIntervalSince1970: 1_767_100_000)

    /// Amounts by how many days ago.
    private func figures(_ amounts: [Int: DailyFigures.Reading], range: DayRange = .week) -> DailyFigures {
        let today = calendar.startOfDay(for: now)
        return DailyFigures(range: range, now: now, calendar: calendar) { date in
            amounts[calendar.dateComponents([.day], from: date, to: today).day ?? -1] ?? .missing
        }
    }

    @Test("Test Today Is Shown And Left Out Of The Mean")
    func testTodayIsLeftOut() {
        let figures = figures([0: .counted(100), 1: .counted(10), 2: .counted(20)])
        #expect(figures.average == 15)
        #expect(figures.bars.count == 8)
        #expect(figures.bars.last?.isToday == true)
        #expect(figures.bars.last?.reading == .counted(100))
    }

    @Test("Test A Day With Nothing Is Not A Zero, And A Part Of A Day Isn't A Day")
    func testMissingAndLeftOut() {
        let figures = figures([1: .counted(10), 2: .leftOut(1), 3: .counted(20)])
        #expect(figures.average == 15)
        #expect(figures.leftOutDays.count == 1)
        #expect(figures.missingDays.count == 4)
        #expect(!figures.isEmpty)
    }

    @Test("Test A Change Needs Three Days On Each Side")
    func testChangeNeedsDays() {
        let week = Dictionary(uniqueKeysWithValues: (1...7).map { ($0, DailyFigures.Reading.counted(30)) })
        #expect(figures(week).change == nil)
        let two = week.merging([8: .counted(10), 9: .counted(10)]) { $1 }
        #expect(figures(two).change == nil)
        let three = two.merging([14: .counted(10)]) { $1 }
        #expect(figures(three).change == 20)
        #expect(figures(three.merging([15: .counted(900)]) { $1 }).change == 20, "the day before that is not in it")
    }

    @Test("Test A Year Is A Bar A Week, Of The Days That Count")
    func testYearIsWeeks() {
        let figures = figures([1: .counted(10), 2: .counted(20), 3: .leftOut(900)], range: .year)
        #expect(figures.bars.count == 52)
        #expect(figures.bars.last?.reading == .counted(15))
        #expect(figures.bars.first?.reading == .missing)
    }

    @Test("Test Nothing At All Is Empty")
    func testEmpty() {
        #expect(figures([:]).isEmpty)
        #expect(figures([:]).average == nil)
    }
}
