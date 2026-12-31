//
//  Date+EXT.swift
//  Compound
//
//  Created by Andrew Coyle on 10/8/24.
//
import Foundation

extension Date {
    func addingTimeInterval(days: Int = 0, hours: Int = 0, minutes: Int = 0) -> Date {
        let dayInterval = TimeInterval(days * 24 * 60 * 60)
        let hourInterval = TimeInterval(hours * 60 * 60)
        let minuteInterval = TimeInterval(minutes * 60)
        return self.addingTimeInterval(dayInterval + hourInterval + minuteInterval)
    }
    
    @MainActor
    static var firstDayOfWeek = Calendar.current.firstWeekday
    
    @MainActor
    static var capitalizedFirstLettersOfWeekdays: [String] {
        let calendar = Calendar.current
        // Adjusted for the different weekday starts
        var weekdays = calendar.shortWeekdaySymbols
        if firstDayOfWeek > 1 {
            for _ in 1..<firstDayOfWeek {
                if let first = weekdays.first {
                    weekdays.append(first)
                    weekdays.removeFirst()
                }
            }
        }
        return weekdays.map { $0.capitalized }
    }
    
    var startOfMonth: Date {
        // Safe: Gregorian month intervals and day arithmetic on a valid date never return nil.
        Calendar.current.dateInterval(of: .month, for: self)!.start
    }
    
    var endOfMonth: Date {
        // Safe: Gregorian month intervals and day arithmetic on a valid date never return nil.
        let lastDay = Calendar.current.dateInterval(of: .month, for: self)!.end
        return Calendar.current.date(byAdding: .day, value: -1, to: lastDay)!
    }
    
    var numberOfDaysInMonth: Int {
        Calendar.current.component(.day, from: endOfMonth)
    }
    
    @MainActor
    var firstWeekDayBeforeStart: Date {
        let startOfMonthWeekday = Calendar.current.component(.weekday, from: startOfMonth)
        var numberFromPreviousMonth = startOfMonthWeekday - Self.firstDayOfWeek
        if numberFromPreviousMonth < 0 {
            numberFromPreviousMonth += 7 // Adjust to a 0-6 range if negative
        }
        // Safe: Gregorian month intervals and day arithmetic on a valid date never return nil.
        return Calendar.current.date(byAdding: .day, value: -numberFromPreviousMonth, to: startOfMonth)!
    }
    
    /// The day as `yyyy-MM-dd`, whatever the phone's calendar and language.
    ///
    /// Put together by hand: screens ask for thousands of these at a time, and a `DateFormatter` made for
    /// each one was most of what they waited for.
    var dayKey: String {
        let day = Calendar(identifier: .gregorian).dateComponents([.year, .month, .day], from: self)
        func padded(_ value: Int?, to length: Int) -> String {
            let digits = String(value ?? 0)
            return String(repeating: "0", count: max(0, length - digits.count)) + digits
        }
        return "\(padded(day.year, to: 4))-\(padded(day.month, to: 2))-\(padded(day.day, to: 2))"
    }
    
    func addingDays(_ days: Int) -> Date {
        Calendar.current.date(byAdding: .day, value: days, to: self) ?? self
    }
    
    /// Parses a dayKey string (yyyy-MM-dd) to a Date at start of day.
    init?(dayKey: String) {
        if let day = Self.day(fromKey: dayKey) {
            self = day
            return
        }
        // Not written the usual way, or not a day there is. The formatter reads some of these, and it is
        // slow to make, so only they pay for it.
        let formatter = DateFormatter()
        formatter.calendar = Calendar(identifier: .gregorian)
        formatter.locale = Locale(identifier: "en_US_POSIX")
        formatter.dateFormat = "yyyy-MM-dd"
        formatter.timeZone = TimeZone.current
        guard let date = formatter.date(from: dayKey) else { return nil }
        self = date
    }
    
    /// A key written as `dayKey` writes it: four digits, two and two, with dashes.
    private static func day(fromKey key: String) -> Date? {
        let characters = Array(key.utf8)
        let dash = UInt8(ascii: "-")
        guard characters.count == 10, characters[4] == dash, characters[7] == dash else { return nil }
        func number(_ range: Range<Int>) -> Int? {
            var value = 0
            for character in characters[range] {
                guard (UInt8(ascii: "0")...UInt8(ascii: "9")).contains(character) else { return nil }
                value = value * 10 + Int(character - UInt8(ascii: "0"))
            }
            return value
        }
        guard let year = number(0..<4), let month = number(5..<7), let day = number(8..<10), year > 0 else { return nil }
        let calendar = Calendar(identifier: .gregorian)
        guard let date = calendar.date(from: DateComponents(year: year, month: month, day: day)) else { return nil }
        // The calendar rolls February 30 over into March. That is no day, so it is left to the formatter.
        let found = calendar.dateComponents([.month, .day], from: date)
        return found.month == month && found.day == day ? date : nil
    }

    /// Returns all day keys from startDate through endDate (inclusive).
    static func dayKeys(from startDate: Date, to endDate: Date) -> [String] {
        let calendar = Calendar.current
        var keys: [String] = []
        var current = calendar.startOfDay(for: startDate)
        let end = calendar.startOfDay(for: endDate)
        while current <= end {
            keys.append(current.dayKey)
            guard let next = calendar.date(byAdding: .day, value: 1, to: current) else { break }
            current = next
        }
        return keys
    }

    @MainActor
    var calendarDisplayDays: [Date] {
        var days: [Date] = []
        // Start with days from the previous month to fill the grid
        let firstDisplayDay = firstWeekDayBeforeStart
        var day = firstDisplayDay
        while day < startOfMonth {
            days.append(day)
            // Safe: Gregorian month intervals and day arithmetic on a valid date never return nil.
            day = Calendar.current.date(byAdding: .day, value: 1, to: day)!
        }
        // Add days of the current month
        for dayOffset in 0..<numberOfDaysInMonth {
            if let newDay = Calendar.current.date(byAdding: .day, value: dayOffset, to: startOfMonth) {
                days.append(newDay)
            }
        }
        return days
    }
    
    var monthInt: Int {
        Calendar.current.component(.month, from: self)
    }
    
    var startOfDay: Date {
        Calendar.current.startOfDay(for: self)
    }
    
    var hourInt: Int {
        Calendar.current.component(.hour, from: self)
    }
    
    var minuteInt: Int {
        Calendar.current.component(.minute, from: self)
    }
    
    var formattedDate: String {
        let formatter = ISO8601DateFormatter()
        formatter.timeZone = .current
        formatter.formatOptions = [.withFullDate]
        return formatter.string(from: self)
    }
    
    var formattedDateHourCombined: String {
        let formatter = ISO8601DateFormatter()
        formatter.timeZone = .current
        return formatter.string(from: self)
    }
    
    /// Formats a time interval as "1h 23m" or "45m"
    static func formatDuration(_ interval: TimeInterval) -> String {
        let hours = Int(interval) / 3600
        let minutes = Int(interval) / 60 % 60
        
        if hours > 0 {
            return "\(hours)h \(minutes)m"
        } else {
            return "\(minutes)m"
        }
    }
}
