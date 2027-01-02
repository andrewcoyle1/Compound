//
//  Calendar+EXT.swift
//  Compound
//

import Foundation

extension Calendar {

    /// The day `date` falls in, without the next one's first instant.
    ///
    /// For finding one day's entries in a whole log: worked out once, and then each entry is only compared with
    /// it. Asking the calendar about every entry is what made screens slower with each year of logs.
    func dayRange(of date: Date) -> Range<Date> { range(of: .day, holding: date) }

    /// The week `date` falls in, without the next one's first instant.
    func weekRange(of date: Date) -> Range<Date> { range(of: .weekOfYear, holding: date) }

    private func range(of component: Component, holding date: Date) -> Range<Date> {
        guard let interval = dateInterval(of: component, for: date) else { return date..<date }
        return interval.start..<interval.end
    }
}
