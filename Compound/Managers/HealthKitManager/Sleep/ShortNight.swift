//
//  ShortNight.swift
//  Compound
//
//  Whether last night was short enough to say so. `maths/src/shortNight.ts` is the reference, and
//  contracts/fixtures/short-night-parity.json holds the two to the same answers.
//

import Foundation

enum ShortNight {

    /// Every one is Compound's own choice, not a finding.
    enum Constants {
        /// Under this many minutes asleep...
        static let under = 360.0
        /// ...and at least this many fewer than usual.
        static let lessThanUsual = 60.0
        /// The usual is the middle of the nights before it, this far back...
        static let windowNights = 28
        /// ...and it takes this many before there is a usual.
        static let leastNights = 14
        /// Less than this is read as a watch that wasn't worn all night, not as a night.
        static let leastMinutes = 120.0
    }

    /// A stretch asleep, in minutes on any one clock.
    struct Span: Equatable {
        let start: Double
        let end: Double
    }

    struct PastNight: Equatable {
        /// 1 is the night before last night.
        let nightsBefore: Int
        let minutes: Double
    }

    struct Finding: Equatable {
        var isShort = false
        /// The minutes they usually sleep, or nil until there are enough nights.
        var usual: Double?
    }

    /// The minutes asleep between `start` and `finish`. A phone and a watch may both hold a night, so each minute
    /// counts once.
    static func minutesAsleep(_ spans: [Span], from start: Double, to finish: Double) -> Double {
        let inside = spans
            .map { Span(start: max($0.start, start), end: min($0.end, finish)) }
            .filter { $0.end > $0.start }
            .sorted { $0.start < $1.start }
        var total = 0.0
        var counted = start
        for span in inside {
            total += max(0, span.end - max(span.start, counted))
            counted = max(counted, span.end)
        }
        return total
    }

    /// `lastNight` is its minutes asleep, 0 when none were found. `past` is in any order.
    static func find(lastNight: Double, past: [PastNight]) -> Finding {
        let nights = past.filter {
            (1...Constants.windowNights).contains($0.nightsBefore) && $0.minutes >= Constants.leastMinutes
        }
        guard nights.count >= Constants.leastNights, let usual = ShortFoodDay.median(nights.map(\.minutes)) else { return Finding() }
        let isShort = lastNight >= Constants.leastMinutes && lastNight < Constants.under
            && usual - lastNight >= Constants.lessThanUsual
        return Finding(isShort: isShort, usual: usual)
    }
}

/// A night that was short, and what they usually sleep. In memory only: it is never saved or sent.
struct ShortNightReading: Equatable, Sendable {
    /// The morning it ended.
    let day: Date
    let minutes: Double
    let usual: Double

    /// A night runs from six in the evening to six the next, so a late one and a nap after it are one night.
    private static let nightEndsAt = 18

    /// Nil unless the night that ended on `now`'s day was short.
    static func make(asleep: [DateInterval], now: Date, calendar: Calendar = .current) -> ShortNightReading? {
        let today = calendar.startOfDay(for: now)
        let spans = asleep.map { ShortNight.Span(start: minutes($0.start), end: minutes($0.end)) }
        func minutesAsleep(nightsBefore: Int) -> Double {
            guard let span = night(before: nightsBefore, today: today, calendar: calendar) else { return 0 }
            return ShortNight.minutesAsleep(spans, from: minutes(span.start), to: minutes(span.end))
        }
        let lastNight = minutesAsleep(nightsBefore: 0)
        let past = (1...ShortNight.Constants.windowNights).map {
            ShortNight.PastNight(nightsBefore: $0, minutes: minutesAsleep(nightsBefore: $0))
        }
        let finding = ShortNight.find(lastNight: lastNight, past: past)
        guard finding.isShort, let usual = finding.usual else { return nil }
        return ShortNightReading(day: today, minutes: lastNight, usual: usual)
    }

    /// Everything `make` looks at.
    static func window(now: Date, calendar: Calendar = .current) -> DateInterval {
        let today = calendar.startOfDay(for: now)
        let first = night(before: ShortNight.Constants.windowNights, today: today, calendar: calendar)
        return DateInterval(start: min(first?.start ?? today, now), end: now)
    }

    private static func night(before nights: Int, today: Date, calendar: Calendar) -> DateInterval? {
        guard let day = calendar.date(byAdding: .day, value: -nights, to: today),
              let dayBefore = calendar.date(byAdding: .day, value: -1, to: day),
              let end = calendar.date(bySettingHour: nightEndsAt, minute: 0, second: 0, of: day),
              let start = calendar.date(bySettingHour: nightEndsAt, minute: 0, second: 0, of: dayBefore) else { return nil }
        return DateInterval(start: start, end: end)
    }

    private static func minutes(_ date: Date) -> Double { date.timeIntervalSinceReferenceDate / 60 }
}
