//
//  DailyFigures.swift
//  Compound
//
//  A figure that is added up day by day, over the days picked. Pure: the day and the calendar are passed in.
//
//  - A day with nothing logged is left out, never counted as zero.
//  - Today is shown and left out of the mean until it is over.
//

import Foundation

enum DayRange: String, CaseIterable, Identifiable {
    case week, fourWeeks, year

    var id: String { rawValue }

    /// Days that are over. Today is one more.
    var days: Int {
        switch self {
        case .week: return 7
        case .fourWeeks: return 28
        case .year: return 364
        }
    }

    var title: String {
        switch self {
        case .week: return String(localized: "Week")
        case .fourWeeks: return String(localized: "4 Weeks")
        case .year: return String(localized: "Year")
        }
    }

    /// What the mean is compared with.
    var beforeText: String {
        switch self {
        case .week: return String(localized: "on the 7 days before")
        case .fourWeeks: return String(localized: "on the 4 weeks before")
        case .year: return String(localized: "on the year before")
        }
    }
}

struct DailyFigures: Equatable {
    enum Reading: Equatable {
        case missing
        /// There is something, and it isn't the whole day.
        case leftOut(Double)
        case counted(Double)

        var amount: Double? {
            switch self {
            case .missing: return nil
            case .leftOut(let amount), .counted(let amount): return amount
            }
        }

        var counted: Double? {
            if case .counted(let amount) = self { return amount }
            return nil
        }
    }

    /// A day, or a week's mean where the range is a year.
    struct Bar: Identifiable, Equatable {
        let date: Date
        let reading: Reading
        var isToday = false
        var id: Date { date }
    }

    /// A change is said only when each side has this many days. Compound's own choice.
    static let leastDaysToCompare = 3

    let bars: [Bar]
    let average: Double?
    let change: Double?
    /// The days over, that count, oldest first.
    let countedDays: [Date]
    let missingDays: [Date]
    let leftOutDays: [Date]

    init(range: DayRange, now: Date, calendar: Calendar, reading: (Date) -> Reading) {
        let today = calendar.startOfDay(for: now)
        func day(_ daysAgo: Int) -> Date { calendar.date(byAdding: .day, value: -daysAgo, to: today) ?? today }
        func bars(_ daysAgo: ClosedRange<Int>) -> [Bar] {
            daysAgo.reversed().map { Bar(date: day($0), reading: reading(day($0))) }
        }

        let days = bars(1...range.days)
        let counted = days.compactMap(\.reading.counted)
        let before = bars((range.days + 1)...(2 * range.days)).compactMap(\.reading.counted)
        average = Self.mean(counted)
        change = min(counted.count, before.count) >= Self.leastDaysToCompare
            ? Self.mean(counted).flatMap { now in Self.mean(before).map { now - $0 } }
            : nil
        countedDays = days.filter { $0.reading.counted != nil }.map(\.date)
        missingDays = days.filter { $0.reading == .missing }.map(\.date)
        leftOutDays = days.filter { $0.reading.amount != nil && $0.reading.counted == nil }.map(\.date)

        if range == .year {
            self.bars = stride(from: 0, to: days.count, by: 7).map { start in
                let week = days[start..<min(start + 7, days.count)]
                return Bar(
                    date: week.first?.date ?? today,
                    reading: Self.mean(week.compactMap(\.reading.counted)).map(Reading.counted) ?? .missing
                )
            }
        } else {
            self.bars = days + [Bar(date: today, reading: reading(today), isToday: true)]
        }
    }

    var isEmpty: Bool { bars.allSatisfy { $0.reading == .missing } }

    /// How many of the days that are over reached `goal`.
    func days(reaching goal: Double, reading: (Date) -> Reading) -> Int {
        countedDays.filter { (reading($0).counted ?? 0) >= goal }.count
    }

    private static func mean(_ values: [Double]) -> Double? {
        values.isEmpty ? nil : values.reduce(0, +) / Double(values.count)
    }
}
