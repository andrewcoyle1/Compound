//
//  PlanNames.swift
//  Compound
//
//  Names for a plan, made from what is in it: "Push Pull Legs", never today's date, which says nothing
//  a year on. Pure, so it is tested here.
//

import Foundation

enum PlanNames {

    enum Reason { case contents, often, season }

    struct Suggestion: Identifiable, Equatable {
        let id: Reason
        let name: String

        var why: String {
            switch id {
            case .contents: return String(localized: "what’s in it")
            case .often: return String(localized: "how often")
            case .season: return String(localized: "when, and what for")
            }
        }
    }

    /// More names than this don't make one that fits.
    private static let mostParts = 4

    /// The best first. A name another plan has gets a number.
    static func suggestions(
        for days: [WorkoutTemplateModel],
        taken: [String],
        objective: OverarchingObjective?,
        now: Date,
        calendar: Calendar = .current
    ) -> [Suggestion] {
        let trained = days.filter { !$0.exercises.isEmpty }
        var names: [(Reason, String)] = []
        if let contents = contents(of: trained) { names.append((.contents, contents)) }
        names.append((.often, String(localized: "\(max(trained.count, 1))-Day Plan")))
        if let objective { names.append((.season, season(objective, now: now, calendar: calendar))) }
        return names.map { Suggestion(id: $0.0, name: unique($0.1, taken: taken)) }
    }

    /// "Push Pull Legs". Nil while a workout has no name of its own.
    static func contents(of trained: [WorkoutTemplateModel]) -> String? {
        var parts: [String] = []
        for day in trained {
            guard let part = stem(of: day.name) else { return nil }
            if !parts.contains(part) { parts.append(part) }
        }
        return (1...mostParts).contains(parts.count) ? parts.joined(separator: " ") : nil
    }

    /// "Push" for "Push Day A" and "Push 2".
    static func stem(of name: String) -> String? {
        guard !PlanDayNames.isDefault(name) else { return nil }
        var words = name.split(whereSeparator: \.isWhitespace).map(String.init)
        if words.count > 1, let last = words.last, isMark(last) { words.removeLast() }
        if words.count > 1, words.last?.lowercased() == "day" { words.removeLast() }
        guard !words.isEmpty, words != ["Day"] else { return nil }
        return words.joined(separator: " ")
    }

    private static func isMark(_ word: String) -> Bool {
        Int(word) != nil || (word.count == 1 && word.first?.isUppercase == true)
    }

    private static func season(_ objective: OverarchingObjective, now: Date, calendar: Calendar) -> String {
        var style = Date.FormatStyle.dateTime.month(.wide)
        style.timeZone = calendar.timeZone
        let month = now.formatted(style)
        let name: String
        switch objective {
        case .loseWeight: name = String(localized: "\(month) Cut")
        case .maintain: name = String(localized: "\(month) Training")
        case .gainWeight: name = String(localized: "\(month) Build")
        }
        // Some languages write a month without a capital.
        return name.prefix(1).localizedUppercase + name.dropFirst()
    }

    /// "Push Pull Legs 2", once there is a first.
    static func unique(_ name: String, taken: [String]) -> String {
        func isTaken(_ name: String) -> Bool { taken.contains { $0.localizedCaseInsensitiveCompare(name) == .orderedSame } }
        guard isTaken(name) else { return name }
        var number = 2
        while isTaken("\(name) \(number)") { number += 1 }
        return "\(name) \(number)"
    }
}
