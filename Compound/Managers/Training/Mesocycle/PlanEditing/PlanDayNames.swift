//
//  PlanDayNames.swift
//  Compound
//
//  The names a plan gives its days until the user names them: "Workout A", "Workout B", "Rest Day".
//

import Foundation

enum PlanDayNames {

    static var rest: String { String(localized: "Rest Day") }

    static func workout(_ letter: String) -> String {
        String(localized: "Workout \(letter)", comment: "A mesocycle day's default name; the letter counts the workout days A, B, C.")
    }

    /// The days with every default name counted again. A rest day takes no letter, and a name the user
    /// typed is theirs.
    static func renumbered(_ days: [WorkoutTemplateModel]) -> [WorkoutTemplateModel] {
        var workouts = 0
        return days.map { day in
            var result = day
            let name: String
            if day.exercises.isEmpty {
                name = rest
            } else {
                name = workout(letter(workouts))
                workouts += 1
            }
            if isDefault(day.name) { result.name = name }
            return result
        }
    }

    static func isDefault(_ name: String) -> Bool {
        let trimmed = name.trimmingCharacters(in: .whitespacesAndNewlines)
        // The English names stay recognized: plans saved before the names were localized carry them.
        if ["Rest", "Rest Day", rest].contains(trimmed) { return true }
        if trimmed.hasPrefix("Workout "), let suffix = trimmed.split(separator: " ").last,
           suffix.count == 1, suffix.first?.isLetter == true { return true }
        return (0..<26).contains { trimmed == workout(letter($0)) }
    }

    private static func letter(_ index: Int) -> String {
        let alphabet = Array("ABCDEFGHIJKLMNOPQRSTUVWXYZ")
        if index < alphabet.count { return String(alphabet[index]) }
        return "\(alphabet[index % alphabet.count])\(index / alphabet.count)"
    }
}
