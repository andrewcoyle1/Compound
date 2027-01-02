//
//  CalendarRangeTests.swift
//  CompoundUnitTests
//

import Foundation
import Testing
@testable import Compound

@Suite struct CalendarRangeTests {

    /// Every hour around a clock change, where a day has 23 or 25 of them.
    @Test("Test A Day And A Week Hold What The Calendar Says", arguments: [(2026, 3, 29), (2026, 10, 25), (2026, 12, 31)])
    func testRanges(year: Int, month: Int, day: Int) throws {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = try #require(TimeZone(identifier: "Europe/Dublin"))
        calendar.firstWeekday = 2
        let noon = try #require(calendar.date(from: DateComponents(year: year, month: month, day: day, hour: 12)))
        let (today, week) = (calendar.dayRange(of: noon), calendar.weekRange(of: noon))

        for hour in -240...240 {
            let date = noon.addingTimeInterval(Double(hour) * 3_600)
            #expect(today.contains(date) == calendar.isDate(date, inSameDayAs: noon))
            #expect(week.contains(date) == calendar.isDate(date, equalTo: noon, toGranularity: .weekOfYear))
        }
        #expect(!today.contains(today.upperBound))
    }

    @Test("Test The Latest Weigh-In Is Found In Any Order")
    func testWeightTrend() {
        let now = Date(timeIntervalSince1970: 1_798_700_000)
        let entry = { (days: Double, kilograms: Double?) in
            BodyMeasurementEntry(id: "\(days)", authorId: "me", weightKg: kilograms, date: now.addingTimeInterval(-days * 86_400))
        }
        let entries = [entry(8, 81), entry(0, nil), entry(1, 80), entry(20, 85), entry(9, 82)]

        for entries in [entries, entries.reversed()] {
            let trend = TodayChecklist.weightTrend(entries, now: now)
            #expect(trend.latest?.weightKg == 80)
            #expect(trend.weekChangeKg == -1)
        }
    }
}
