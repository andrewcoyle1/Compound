//
//  ShortNightTests.swift
//  CompoundUnitTests
//

import Foundation
import Testing
@testable import Compound

private struct Fixture: Decodable {
    struct Case<Input: Decodable, Expected: Decodable>: Decodable {
        let name: String
        let input: Input
        let expected: Expected
    }
    struct Night: Decodable {
        let nightsBefore: Int
        let minutes: Double
    }
    struct Nights: Decodable {
        let lastNight: Double
        let past: [Night]
    }
    struct Finding: Decodable {
        let isShort: Bool
        let usual: Double?
    }
    struct Span: Decodable {
        let start: Double
        let end: Double

        enum CodingKeys: String, CodingKey {
            case start = "from"
            case end = "to"
        }
    }
    struct Spans: Decodable {
        let spans: [Span]
        let start: Double
        let end: Double

        enum CodingKeys: String, CodingKey {
            case spans
            case start = "from"
            case end = "to"
        }
    }

    let shortNight: [Case<Nights, Finding>]
    let minutesAsleep: [Case<Spans, Double>]
}

/// The Swift copy of `maths/src/shortNight.ts` against the cases both read.
struct ShortNightParityTests {

    private func fixture() throws -> Fixture {
        let url = URL(fileURLWithPath: #filePath)
            .deletingLastPathComponent().deletingLastPathComponent()
            .deletingLastPathComponent().deletingLastPathComponent()
            .appendingPathComponent("contracts/fixtures/short-night-parity.json")
        return try JSONDecoder().decode(Fixture.self, from: Data(contentsOf: url))
    }

    @Test("The same nights are short as in the shared maths")
    func shortNight() throws {
        let cases = try fixture().shortNight
        #expect(cases.count > 10)
        for night in cases {
            let finding = ShortNight.find(
                lastNight: night.input.lastNight,
                past: night.input.past.map { ShortNight.PastNight(nightsBefore: $0.nightsBefore, minutes: $0.minutes) }
            )
            #expect(finding.isShort == night.expected.isShort, "\(night.name)")
            #expect(finding.usual == night.expected.usual, "\(night.name)")
        }
    }

    @Test("Each minute asleep counts once, as in the shared maths")
    func minutesAsleep() throws {
        for item in try fixture().minutesAsleep {
            let spans = item.input.spans.map { ShortNight.Span(start: $0.start, end: $0.end) }
            #expect(ShortNight.minutesAsleep(spans, from: item.input.start, to: item.input.end) == item.expected, "\(item.name)")
        }
    }
}

/// Which hours are last night, and who is told.
@MainActor
struct ShortNightReadingTests {

    private let calendar: Calendar = {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(identifier: "Europe/Dublin") ?? .gmt
        return calendar
    }()

    private func date(_ day: Int, _ hour: Int, _ minute: Int = 0) -> Date {
        calendar.date(from: DateComponents(year: 2027, month: 2, day: day, hour: hour, minute: minute)) ?? .distantPast
    }

    /// Seven hours and ten minutes from 11 pm, on each night that ended before the 20th.
    private var usualNights: [DateInterval] {
        (1...28).map { DateInterval(start: date(19 - $0, 23), duration: 430 * 60) }
    }

    private func read(_ lastNight: [DateInterval], at now: Date? = nil) -> ShortNightReading? {
        ShortNightReading.make(asleep: usualNights + lastNight, now: now ?? date(20, 8), calendar: calendar)
    }

    @Test("A night that starts before midnight and one that starts after are both last night")
    func lastNight() {
        let early = read([DateInterval(start: date(19, 23), duration: 320 * 60)])
        #expect(early?.minutes == 320)
        #expect(early?.usual == 430)
        #expect(early?.day == date(20, 0))
        #expect(read([DateInterval(start: date(20, 1), duration: 320 * 60)])?.minutes == 320)
    }

    @Test("A nap later in the day is added to the night")
    func nap() {
        let night = DateInterval(start: date(20, 1), duration: 320 * 60)
        #expect(read([night, DateInterval(start: date(20, 14), duration: 60 * 60)], at: date(20, 16)) == nil)
    }

    @Test("Nothing found is never called a short night")
    func nothingFound() {
        #expect(read([]) == nil)
    }

    @Test("What is read reaches back four weeks")
    func window() {
        let window = ShortNightReading.window(now: date(20, 8), calendar: calendar)
        #expect(window.end == date(20, 8))
        #expect(usualNights.allSatisfy { window.contains($0.start) })
    }

    @Test("The answer is kept for each person on this phone")
    func answer() throws {
        let defaults = try #require(UserDefaults(suiteName: "ShortNightTests.\(UUID().uuidString)"))
        let store = ReminderStore(userId: "me", defaults: defaults)
        #expect(store.sleepAnswer == nil)
        store.sleepAnswer = .yes(day: date(20, 8))
        #expect(store.sleepAnswer == .yes(day: date(20, 8)))
        #expect(ReminderStore(userId: "someone else", defaults: defaults).sleepAnswer == nil)
        store.sleepAnswer = .declined
        #expect(store.sleepAnswer == .declined)
    }

    #if canImport(HealthKit)
    @Test("A read that fails says nothing")
    func failedRead() async {
        let now = Date()
        let manager = HealthKitManager(service: MockHealthService.afterAShortNight(now: now))
        await manager.readLastNight(now: now)
        #expect(manager.shortNight?.usual == 430)

        let failing = HealthKitManager(service: MockHealthService(showError: true))
        await failing.readLastNight(now: now)
        #expect(failing.shortNight == nil)
    }
    #endif
}
