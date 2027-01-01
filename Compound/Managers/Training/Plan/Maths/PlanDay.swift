//
//  PlanDay.swift
//  Compound
//

/// Days written "YYYY-MM-DD", as `maths/src/dayKey.ts` counts them: nothing here meets a time zone or a clock. Written like
/// this, days compare in calendar order as strings.
enum PlanDay {

    /// The day `days` after this one, or before it when negative.
    static func adding(_ days: Int, to day: String) -> String {
        written(number(day) + days)
    }

    /// Whole days from `start` to `end`, negative when `end` is earlier.
    static func days(from start: String, to end: String) -> Int {
        number(end) - number(start)
    }

    /// 1 for Monday to 7 for Sunday.
    static func weekday(_ day: String) -> Int {
        // 1 January 1970 was a Thursday.
        remainder(number(day) + 3, 7) + 1
    }

    static func monday(of day: String) -> String {
        adding(1 - weekday(day), to: day)
    }

    /// Whether this is a day in the calendar, written as it should be.
    static func isDay(_ day: String) -> Bool {
        written(number(day)) == day
    }

    /// Days since 1 January 1970. The years are counted from March, so that a leap day ends one
    /// (https://howardhinnant.github.io/date_algorithms.html).
    private static func number(_ day: String) -> Int {
        let parts = day.split(separator: "-").compactMap { Int($0) }
        guard parts.count == 3 else { return 0 }
        let year = parts[1] > 2 ? parts[0] : parts[0] - 1
        let era = (year - remainder(year, 400)) / 400
        let yearOfEra = remainder(year, 400)
        let dayOfYear = (153 * (parts[1] + (parts[1] > 2 ? -3 : 9)) + 2) / 5 + parts[2] - 1
        return era * 146_097 + yearOfEra * 365 + yearOfEra / 4 - yearOfEra / 100 + dayOfYear - 719_468
    }

    private static func written(_ number: Int) -> String {
        let shifted = number + 719_468
        let dayOfEra = remainder(shifted, 146_097)
        let era = (shifted - dayOfEra) / 146_097
        let yearOfEra = (dayOfEra - dayOfEra / 1_460 + dayOfEra / 36_524 - dayOfEra / 146_096) / 365
        let dayOfYear = dayOfEra - (365 * yearOfEra + yearOfEra / 4 - yearOfEra / 100)
        let fromMarch = (5 * dayOfYear + 2) / 153
        let month = fromMarch < 10 ? fromMarch + 3 : fromMarch - 9
        let year = yearOfEra + era * 400 + (month <= 2 ? 1 : 0)
        return [padded(year, 4), padded(month, 2), padded(dayOfYear - (153 * fromMarch + 2) / 5 + 1, 2)].joined(separator: "-")
    }

    private static func padded(_ number: Int, _ digits: Int) -> String {
        let text = String(number)
        return String(repeating: "0", count: max(0, digits - text.count)) + text
    }

    private static func remainder(_ number: Int, _ divisor: Int) -> Int {
        (number % divisor + divisor) % divisor
    }
}

/// Rounding as JavaScript does it, so that the plan is the same one on both sides.
enum PlanRounding {

    /// `Math.round`: a half goes up, below zero too.
    static func whole(_ value: Double) -> Int {
        let down = value.rounded(.down)
        return Int(value - down >= 0.5 ? down + 1 : down)
    }

    static func five(_ minutes: Double) -> Int {
        whole(minutes / 5) * 5
    }

    static func downToFive(_ minutes: Double) -> Int {
        Int((minutes / 5).rounded(.down)) * 5
    }
}
