//
//  CircleWords.swift
//  Compound
//

import Foundation

/// How the circle is put into words, on the bar, on a face and under a workout.
enum CircleWords {

    static func ago(_ date: Date, now: Date = .now) -> String {
        guard now.timeIntervalSince(date) >= 60 else { return String(localized: "just now") }
        let formatter = RelativeDateTimeFormatter()
        formatter.dateTimeStyle = .named
        formatter.unitsStyle = .short
        return formatter.localizedString(for: date, relativeTo: now)
    }

    /// "Friday" within the last week, else "December 12".
    static func day(_ date: Date, now: Date = .now, calendar: Calendar = .current) -> String {
        let days = calendar.dateComponents([.day], from: calendar.startOfDay(for: date), to: calendar.startOfDay(for: now)).day ?? 0
        return days < 7 ? date.formatted(.dateTime.weekday(.wide)) : date.formatted(.dateTime.month(.wide).day())
    }

    /// "3rd"
    static func ordinal(_ number: Int) -> String {
        let formatter = NumberFormatter()
        formatter.numberStyle = .ordinal
        return formatter.string(from: NSNumber(value: number)) ?? "\(number)"
    }

    /// "January 15"
    static func date(_ date: Date) -> String { date.formatted(.dateTime.month(.wide).day()) }

    /// Under the bar's figure: who is on it, without saying who isn't.
    static func company(_ bar: SharedBar) -> String {
        if bar.isReaderAway { return String(localized: "this week, without you") }
        return bar.awayHues.isEmpty ? company(bar.people.count) : String(localized: "this week")
    }

    static func company(_ people: Int) -> String {
        switch people {
        case ...1: String(localized: "this week, just you")
        case 2: String(localized: "this week, both of you")
        default: String(localized: "this week, all of you")
        }
    }

    /// "Maya, 3 of 4 this week, trained today", so that the color is never the only sign.
    static func spoken(_ member: CircleMember) -> String {
        let name = member.isCurrentUser ? String(localized: "You") : member.name
        if let back = member.awayUntil { return name + ", " + String(localized: "on a break until \(date(back))") }
        return [
            name,
            String(localized: "\(member.sessionsThisWeek) of \(member.weeklyGoal) this week"),
            member.trainedToday ? String(localized: "trained today") : nil
        ].compactMap { $0 }.joined(separator: ", ")
    }

    /// The whole bar in one sentence for VoiceOver.
    static func spoken(_ bar: SharedBar) -> String {
        String(localized: "\(bar.plates.count) of \(bar.total) workouts") + ", " + company(bar)
    }

    /// "Maya, Priya and Tom", or the first two and how many more.
    static func list(_ names: [String], most: Int = 3) -> String {
        guard names.count > most else { return names.formatted(.list(type: .and)) }
        return (Array(names.prefix(most - 1)) + [String(localized: "\(names.count - most + 1) more")]).formatted(.list(type: .and))
    }

    /// Who cheered: the people the reader knows by name, then how many more. The reader is "you", last.
    static func cheers(_ names: [String], isCheered: Bool, others: Int) -> String {
        var parts = names
        if isCheered { parts.append(names.isEmpty && others == 0 ? String(localized: "You") : String(localized: "you")) }
        if others > 0 { parts.append(String(localized: "\(others) more")) }
        return parts.isEmpty ? String(localized: "No cheers yet") : parts.formatted(.list(type: .and))
    }
}
