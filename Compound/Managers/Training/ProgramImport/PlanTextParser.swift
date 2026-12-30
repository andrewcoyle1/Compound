//
//  PlanTextParser.swift
//  Compound
//
//  A plan's words, read off a photo of a notebook or a screenshot, as the same `ProgramSheet` a
//  spreadsheet makes, so that the same page checks it. A line with sets and reps is an exercise; one
//  without, above some, names the day. Nothing is guessed: a line that is neither is left out.
//

import Foundation

enum PlanTextParser {

    static func parse(_ text: String) throws -> ProgramSheet {
        var days: [ProgramSheet.Day] = []
        var heading: String?
        // A name with no sets of its own yet, and whether it is above the exercises rather than between two.
        var pending: String?
        var isAbove = true
        for (index, raw) in text.components(separatedBy: .newlines).enumerated() {
            let line = raw.trimmingCharacters(in: .whitespacesAndNewlines.union(CharacterSet(charactersIn: "•-–*·")))
            guard !line.isEmpty else {
                isAbove = true
                continue
            }
            let own = row(line, number: index + 1)
            if let row = own ?? pending.flatMap({ self.row("\($0) \(line)", number: index + 1) }) {
                if own != nil, isAbove, heading == nil { heading = pending }
                if heading != nil || days.isEmpty {
                    let name = heading ?? String(localized: "Day \(days.count + 1)")
                    days.append(ProgramSheet.Day(name: name, isRest: false, rows: [], sourceRow: index + 1))
                    heading = nil
                }
                days[days.count - 1].rows.append(row)
                pending = nil
                isAbove = false
            } else if looksLikeDay(line) {
                heading = line.trimmingCharacters(in: CharacterSet(charactersIn: ":"))
                pending = nil
            } else if line.contains(where: \.isLetter) {
                if isAbove, heading == nil { heading = pending }
                pending = line
            }
        }
        guard !days.isEmpty else { throw ProgramImportError.noExercises }
        let named = unique(days)
        let block = ProgramSheet.Block(name: String(localized: "My Plan"), weeks: [ProgramSheet.Week(label: "1", days: named)])
        return ProgramSheet(title: nil, blocks: [block])
    }

    /// "Bench Press 3 x 8-12", "3x8 Bench Press" or "Bench Press 3 sets of 10".
    private static func row(_ line: String, number: Int) -> ProgramSheet.Row? {
        // The reps are a whole number, so that "12 x 2026" isn't twelve sets of 202.
        let scheme = #/(\d{1,2})\s*(?:x|×|\*|sets?\s*(?:of|x|×)?)\s*(\d{1,3})(?!\d)(?:\s*(?:-|–|to)\s*(\d{1,3}))?\s*(?:reps?)?/#.ignoresCase()
        guard let match = line.firstMatch(of: scheme),
              let sets = Int(match.1), (1...12).contains(sets),
              let low = Double(match.2), low > 0 else { return nil }
        let before = String(line[..<match.range.lowerBound]), after = String(line[match.range.upperBound...])
        // What follows the sets is a weight or a note when there is a name before them.
        let name = tidied(before).isEmpty ? tidied(after) : tidied(before)
        guard name.filter(\.isLetter).count > 2 else { return nil }
        let high = match.3.flatMap { Double($0) } ?? low
        return ProgramSheet.Row(
            exerciseName: name, workingSets: sets, reps: ValueRange(low: low, high: high),
            perSide: line.lowercased().contains("per leg") || line.lowercased().contains("per arm") || line.lowercased().contains("each side"),
            rirPerSet: [], restUnit: .seconds, substitutions: [], sourceRow: number
        )
    }

    /// "1. Bench Press:" is "Bench Press".
    private static func tidied(_ text: String) -> String {
        text.replacing(#/^\s*\d{1,2}[.)]\s+/#, with: "")
            .trimmingCharacters(in: .whitespacesAndNewlines.union(.punctuationCharacters).union(CharacterSet(charactersIn: "|@")))
    }

    private static func looksLikeDay(_ line: String) -> Bool {
        let words = line.lowercased()
        return line.hasSuffix(":") || words.firstMatch(of: #/^(day|workout|week)\s*\w{1,2}\b|^(mon|tues?|wednes|thurs?|fri|satur|sun)(day)?\b/#) != nil
            || ["push", "pull", "legs", "upper", "lower", "full body", "arms", "chest", "back", "shoulders"].contains(words)
    }

    /// Two days of one name would be read as one.
    private static func unique(_ days: [ProgramSheet.Day]) -> [ProgramSheet.Day] {
        var seen: [String: Int] = [:]
        return days.map { day in
            var day = day
            seen[day.name, default: 0] += 1
            if let count = seen[day.name], count > 1 { day.name += " \(count)" }
            return day
        }
    }
}
