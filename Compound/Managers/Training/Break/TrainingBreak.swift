//
//  TrainingBreak.swift
//  Compound
//
//  Days away from training, for any reason or none. A break has a date and ends by itself. It is kept in the
//  private settings with the ones before it, because a week with a break in it never ends the streak.
//

import Foundation

struct TrainingBreak: Codable, Sendable, Equatable {
    /// The start of the first day away.
    var from: Date
    /// The start of the day back, which isn't one of them.
    var until: Date

    enum CodingKeys: String, CodingKey {
        case from
        case until
    }

    /// The longest one that can be set. Compound's own choice, and a little under what the server allows.
    static let longestDays = 365

    func contains(_ date: Date) -> Bool { date >= from && date < until }

    func touches(_ interval: DateInterval) -> Bool {
        from < until && from < interval.end && until > interval.start
    }
}

extension PrivateUserSettings {

    /// The day back, for someone away now.
    func breakUntil(now: Date = .now) -> Date? {
        trainingBreaks?.last { $0.contains(now) }?.until
    }

    /// When the last break that is over ended.
    func lastBreakEnd(by now: Date) -> Date? {
        trainingBreaks?.map(\.until).filter { $0 <= now }.max()
    }

    /// From today. On a break already, its day back moves.
    mutating func startBreak(until date: Date, now: Date = .now, calendar: Calendar = .current) {
        let back = calendar.startOfDay(for: date)
        var breaks = trainingBreaks ?? []
        if let index = breaks.lastIndex(where: { $0.contains(now) }) {
            breaks[index].until = back
        } else {
            breaks.append(TrainingBreak(from: calendar.startOfDay(for: now), until: back))
        }
        trainingBreaks = breaks
    }

    /// Back today. One that began today was none, and goes.
    mutating func endBreak(now: Date = .now, calendar: Calendar = .current) {
        guard var breaks = trainingBreaks, let index = breaks.lastIndex(where: { $0.contains(now) }) else { return }
        let today = calendar.startOfDay(for: now)
        if breaks[index].from >= today {
            breaks.remove(at: index)
        } else {
            breaks[index].until = today
        }
        // Empty rather than nil: saves merge, so a nil would leave the break there.
        trainingBreaks = breaks
    }
}
