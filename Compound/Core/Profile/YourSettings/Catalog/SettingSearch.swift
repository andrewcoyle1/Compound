//
//  SettingSearch.swift
//  Compound
//
//  Finds a setting from the words somebody has, not the words we use. "Too loud", "lbs" and "stop texting
//  me" all have to land. A misspelling still matches, and nothing found shows the closest instead of an
//  empty screen.
//

import Foundation

enum SettingFind: Hashable, Identifiable {
    case setting(SettingKey)
    case place(SettingPlace)

    var id: String {
        switch self {
        case .setting(let key): "setting-\(key.rawValue)"
        case .place(let place): "place-\(place.rawValue)"
        }
    }

    static var all: [SettingFind] { SettingKey.offered.map(SettingFind.setting) + SettingPlace.allCases.filter(\.isInApp).map(SettingFind.place) }

    var title: String {
        switch self {
        case .setting(let key): key.title
        case .place(let place): place.title
        }
    }

    fileprivate var text: String {
        switch self {
        case .setting(let key): ([key.title, key.detail, key.words] + key.options.map(\.title)).joined(separator: ", ")
        case .place(let place): [place.title, place.detail, place.words].joined(separator: ", ")
        }
    }
}

struct SettingResults: Equatable {
    var found: [SettingFind] = []
    /// None of these says it: they are only near.
    var isClosest = false
    /// Something the app doesn't have, and what to do instead.
    var answer: String?
}

struct SettingSearch {
    private struct Entry {
        let find: SettingFind
        let title: Set<String>
        let words: Set<String>
    }

    /// How well an entry says it, or how far it is from saying it, and where it stands in the list.
    private struct Match {
        let index: Int
        let find: SettingFind
        let value: Int
    }

    private enum Score {
        static let title = 6
        static let word = 4
        static let start = 3
        static let typo = 2
        static let shortestStart = 3
        static let shortestTypo = 4
        static let longWord = 8
        static let most = 12
    }

    private let entries: [Entry]
    private let fillers: Set<String>

    init(finds: [SettingFind] = SettingFind.all) {
        entries = finds.map { Entry(find: $0, title: Set(Self.tokens($0.title)), words: Set(Self.tokens($0.text))) }
        fillers = Set(Self.tokens(String(
            localized: "the, a, an, my, me, i, it, is, to, of, in, on, and, or, how, do, does, can, change, set, setting, settings, want, make, please, why, when, what, for, with, this, that, app, turn, stop, too, so, be, not, don't, dont",
            comment: "Search: words that say nothing about which setting is meant, separated by commas. Give the ones used in your language."
        )))
    }

    func results(for query: String) -> SettingResults {
        let typed = Self.tokens(query)
        let telling = typed.filter { !fillers.contains($0) }
        let asked = telling.isEmpty ? typed : telling
        guard !asked.isEmpty else { return SettingResults() }

        let matches: [Match] = entries.enumerated().map { index, entry in
            Match(index: index, find: entry.find, value: score(asked, in: entry))
        }
        let scored: [Match] = matches
            .filter { $0.value > 0 }
            .sorted { $0.value == $1.value ? $0.index < $1.index : $0.value > $1.value }
        let answer = Self.answer(for: asked)
        guard let best = scored.first?.value else {
            return SettingResults(found: Array(closest(to: asked).prefix(3)), isClosest: true, answer: answer)
        }
        // Everything that says it nearly as well as the best does.
        let found = scored.filter { $0.value * 2 > best }.prefix(Score.most).map(\.find)
        return SettingResults(found: found, isClosest: best <= Score.typo && answer != nil, answer: answer)
    }

    private func score(_ asked: [String], in entry: Entry) -> Int {
        asked.reduce(0) { $0 + score($1, in: entry) }
    }

    private func score(_ word: String, in entry: Entry) -> Int {
        if entry.title.contains(word) { return Score.title }
        if entry.words.contains(word) { return Score.word }
        if word.count >= Score.shortestStart,
           entry.words.contains(where: { $0.hasPrefix(word) || ($0.count >= Score.shortestTypo && word.hasPrefix($0)) }) {
            return Score.start
        }
        guard word.count >= Score.shortestTypo else { return 0 }
        let allowed = word.count >= Score.longWord ? 2 : 1
        return entry.words.contains { $0.count >= Score.shortestTypo && Self.distance(word, $0) <= allowed } ? Score.typo : 0
    }

    /// By how few letters stand between the words, however many that is.
    private func closest(to asked: [String]) -> [SettingFind] {
        let matches: [Match] = entries.enumerated().map { index, entry in
            let words = entry.words.filter { $0.count > 2 }
            let distances: [Int] = asked.flatMap { word in words.map { Self.distance(word, $0) } }
            return Match(index: index, find: entry.find, value: distances.min() ?? .max)
        }
        return matches
            .sorted { $0.value == $1.value ? $0.index < $1.index : $0.value < $1.value }
            .map(\.find)
    }

    /// Lowercase, without accents, split where a word ends.
    static func tokens(_ text: String) -> [String] {
        text.folding(options: [.caseInsensitive, .diacriticInsensitive], locale: .current)
            .replacingOccurrences(of: "’", with: "'")
            .split { !($0.isLetter || $0.isNumber || $0 == "'") }
            .map(String.init)
    }

    /// Letters to add, drop, change or swap to get from one word to the other.
    static func distance(_ first: String, _ second: String) -> Int {
        let from = Array(first), into = Array(second)
        guard !from.isEmpty, !into.isEmpty else { return max(from.count, into.count) }
        var rows = [Array(0...into.count)]
        for row in 1...from.count {
            var line = [row] + Array(repeating: 0, count: into.count)
            for column in 1...into.count {
                let change = from[row - 1] == into[column - 1] ? 0 : 1
                line[column] = min(rows[row - 1][column] + 1, line[column - 1] + 1, rows[row - 1][column - 1] + change)
                if row > 1, column > 1, from[row - 1] == into[column - 2], from[row - 2] == into[column - 1] {
                    line[column] = min(line[column], rows[row - 2][column - 2] + 1)
                }
            }
            rows.append(line)
        }
        return rows[from.count][into.count]
    }

    // MARK: - What the app doesn't have

    private static func answer(for asked: [String]) -> String? {
        missing.first { !Set(tokens($0.words)).isDisjoint(with: asked) }?.answer
    }

    private static var missing: [(words: String, answer: String)] {
        [
            (
                String(localized: "dark, light, night, theme", comment: "Search words, separated by commas. Give the ones used in your language."),
                String(localized: "Light and dark follow your iPhone. Change it in the iPhone's Settings, Display & Brightness.")
            ),
            (
                String(localized: "language, spanish, english", comment: "Search words, separated by commas. Give the ones used in your language."),
                String(localized: "The language follows your iPhone. Change it in the iPhone's Settings, Apps, Compound.")
            ),
            (
                String(localized: "font, letters, bigger, larger, tiny, read, blurry", comment: "Search words, separated by commas. Give the ones used in your language."),
                String(localized: "Text size follows your iPhone. Change it in the iPhone's Settings, Accessibility.")
            ),
            (
                String(localized: "stone, stones, stonnes", comment: "Search words for the British unit of weight, separated by commas."),
                String(localized: "Weight comes in two. We don't have stone. These are the closest.")
            ),
            (
                String(localized: "password, passcode, pin", comment: "Search words, separated by commas. Give the ones used in your language."),
                String(localized: "There's no password. You sign in with Apple or Google, and they keep it.")
            )
        ]
    }
}
