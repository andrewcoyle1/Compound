//
//  CircleWords.swift
//  Compound
//

import Foundation

/// How the circle is put into words, on the bar, on a face and under a workout.
enum CircleWords {

    /// "40 min ago, 3rd of 4 this week". Past the goal there is no "of".
    static func when(_ date: Date, number: Int, goal: Int, now: Date = .now) -> String {
        [ago(date, now: now), place(number, of: goal)].joined(separator: ", ")
    }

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

    static func place(_ number: Int, of goal: Int) -> String {
        let formatter = NumberFormatter()
        formatter.numberStyle = .ordinal
        let ordinal = formatter.string(from: NSNumber(value: number)) ?? "\(number)"
        return number > goal
            ? String(localized: "\(ordinal) this week")
            : String(localized: "\(ordinal) of \(goal) this week")
    }

    /// Under the bar's figure: who is on it.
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
        return [
            name,
            String(localized: "\(member.sessionsThisWeek) of \(member.weeklyGoal) this week"),
            member.trainedToday ? String(localized: "trained today") : nil
        ].compactMap { $0 }.joined(separator: ", ")
    }

    /// The whole bar in one sentence for VoiceOver.
    static func spoken(_ bar: SharedBar) -> String {
        String(localized: "\(bar.plates.count) of \(bar.total) workouts") + ", " + company(bar.people.count)
    }

    /// Who cheered: the people the reader knows by name, then how many more. The reader is "you", last.
    static func cheers(_ names: [String], isCheered: Bool, others: Int) -> String {
        var parts = names
        if isCheered { parts.append(names.isEmpty && others == 0 ? String(localized: "You") : String(localized: "you")) }
        if others > 0 { parts.append(String(localized: "\(others) more")) }
        return parts.isEmpty ? String(localized: "No cheers yet") : parts.formatted(.list(type: .and))
    }
}
