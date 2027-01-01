//
//  FuzzySearch.swift
//  Compound
//
//  How every search field over a list on the phone matches, by the React Native app's rule
//  (`mobile/src/search.ts`): forgiving of typos, case, accents and punctuation. One thing differs. Two
//  letters swapped count as one typo here and two there, so "chikcen" finds chicken.
//

import Foundation

enum FuzzySearch {

    enum Order {
        /// Matched as typed before matched with typos, then by field, then by where in it, then by how many typos.
        case bestFirst
        /// The list's own order, such as by date. Typos would mix with the rest, so they count only when nothing
        /// matches as typed.
        case asListed
    }

    /// A shorter query matches only as typed: one typo in four letters already finds "seat" for "sqat".
    private static let shortestWithTypos = 5
    /// The share of a query's letters that may be wrong: one in five to seven, two in eight to eleven.
    private static let typoShare = 0.26

    private struct Match {
        let index: Int
        let isFuzzy: Bool
        let field: Int
        /// Where it matched as typed, or how many typos it took.
        let how: Int

        static func isBetter(_ one: Match, _ other: Match) -> Bool {
            if one.isFuzzy != other.isFuzzy { return !one.isFuzzy }
            return (one.field, one.how, one.index) < (other.field, other.how, other.index)
        }
    }

    // MARK: - Searching

    /// The items that match, best first. `fields` gives each one's texts, most important first. A blank query
    /// matches nothing.
    static func search<Item>(_ items: [Item], for query: String, fields: (Item) -> [[String]]) -> [Item] {
        matches(in: items, for: query, fields: fields).sorted(by: Match.isBetter).map { items[$0.index] }
    }

    /// What a list shows while its search field holds `query`: everything, until something is typed.
    static func narrow<Item>(
        _ items: [Item], to query: String, order: Order = .bestFirst, fields: (Item) -> [[String]]
    ) -> [Item] {
        guard !query.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else { return items }
        switch order {
        case .bestFirst:
            return search(items, for: query, fields: fields)
        case .asListed:
            let found = matches(in: items, for: query, fields: fields)
            let asTyped = found.filter { !$0.isFuzzy }
            return (asTyped.isEmpty ? found : asTyped).map { items[$0.index] }
        }
    }

    /// Lowercase, without accents, and a space for anything that is neither a letter nor a number.
    static func normalized(_ text: String) -> String {
        var result = String.UnicodeScalarView()
        result.append(contentsOf: letters(text))
        return String(result)
    }

    // MARK: - Matching

    /// Every item's best match, in the items' order.
    private static func matches<Item>(in items: [Item], for query: String, fields: (Item) -> [[String]]) -> [Match] {
        let needle = letters(query)
        guard !needle.isEmpty else { return [] }
        let pattern = TypoPattern(needle)
        let allowed = needle.count < shortestWithTypos ? 0 : Int(Double(needle.count) * typoShare)
        return items.enumerated().compactMap { index, item in
            var best: Match?
            for (field, texts) in fields(item).enumerated() {
                for text in texts where !text.isEmpty {
                    // Once one matches as typed, no typo can beat it.
                    let mayHaveTypos = allowed > 0 && best?.isFuzzy != false
                    guard let found = find(needle, in: letters(text), typos: mayHaveTypos ? pattern : nil, allowed: allowed) else { continue }
                    let match = Match(index: index, isFuzzy: found.isFuzzy, field: field, how: found.how)
                    if best.map({ Match.isBetter(match, $0) }) ?? true { best = match }
                }
            }
            return best
        }
    }

    private static func find(
        _ needle: [Unicode.Scalar], in text: [Unicode.Scalar], typos pattern: TypoPattern?, allowed: Int
    ) -> (isFuzzy: Bool, how: Int)? {
        if let place = place(of: needle, in: text) { return (false, place) }
        guard let typos = pattern?.fewestTypos(in: text), typos <= allowed else { return nil }
        return (true, typos)
    }

    /// 0 the whole text, 1 its start, 2 a word's start, 3 anywhere.
    private static func place(of needle: [Unicode.Scalar], in text: [Unicode.Scalar]) -> Int? {
        guard needle.count <= text.count else { return nil }
        var isInside = false
        for start in 0...(text.count - needle.count) where text[start] == needle[0] {
            guard text[start..<(start + needle.count)].elementsEqual(needle) else { continue }
            if start == 0 { return text.count == needle.count ? 0 : 1 }
            if text[start - 1] == " " { return 2 }
            isInside = true
        }
        return isInside ? 3 : nil
    }

    private static func letters(_ text: String) -> [Unicode.Scalar] {
        // Most text is plain, and looking up what a letter is takes most of the time.
        var result = text.utf8.allSatisfy { $0 < 128 } ? plainLetters(text) : anyLetters(text)
        if result.last == " " { result.removeLast() }
        return result
    }

    private static func plainLetters(_ text: String) -> [Unicode.Scalar] {
        var result: [Unicode.Scalar] = []
        result.reserveCapacity(text.utf8.count)
        for scalar in text.unicodeScalars {
            switch scalar {
            case "a"..."z", "0"..."9": result.append(scalar)
            case "A"..."Z": result.append(Unicode.Scalar(UInt8(scalar.value) | 0x20))
            default: appendSpace(to: &result)
            }
        }
        return result
    }

    private static func anyLetters(_ text: String) -> [Unicode.Scalar] {
        var result: [Unicode.Scalar] = []
        for scalar in text.decomposedStringWithCanonicalMapping.unicodeScalars {
            switch scalar.properties.generalCategory {
            case .nonspacingMark, .spacingMark, .enclosingMark:
                continue
            case .uppercaseLetter, .lowercaseLetter, .titlecaseLetter, .modifierLetter, .otherLetter,
                 .decimalNumber, .letterNumber, .otherNumber:
                result.append(contentsOf: scalar.properties.lowercaseMapping.unicodeScalars)
            default:
                appendSpace(to: &result)
            }
        }
        return result
    }

    private static func appendSpace(to result: inout [Unicode.Scalar]) {
        if let last = result.last, last != " " { result.append(" ") }
    }
}

/// Counts the fewest letters to add, drop, change or swap for a query to appear somewhere in a text. It reads
/// the text once, a column of the usual distance table at a time in the bits of two words (Myers 1999, with
/// Hyyrö's swaps, 2003), which keeps a whole library quick to search at every letter.
private struct TypoPattern {
    private let count: Int
    private let plain: [UInt64]
    private let others: [Unicode.Scalar: UInt64]

    /// Nil past 64 letters, which then match only as typed.
    init?(_ needle: [Unicode.Scalar]) {
        guard (1...UInt64.bitWidth).contains(needle.count) else { return nil }
        count = needle.count
        var plain = [UInt64](repeating: 0, count: 128)
        var others: [Unicode.Scalar: UInt64] = [:]
        for (index, letter) in needle.enumerated() {
            let bit: UInt64 = 1 << UInt64(index)
            if letter.isASCII { plain[Int(letter.value)] |= bit } else { others[letter, default: 0] |= bit }
        }
        self.plain = plain
        self.others = others
    }

    func fewestTypos(in text: [Unicode.Scalar]) -> Int {
        let last: UInt64 = 1 << UInt64(count - 1)
        var (rises, falls): (UInt64, UInt64) = (.max, 0)
        var (diagonal, before): (UInt64, UInt64) = (.max, 0)
        var typos = count
        var fewest = count
        for letter in text {
            let here = letter.isASCII ? plain[Int(letter.value)] : others[letter] ?? 0
            let swapped = ((~diagonal & here) << 1) & before
            diagonal = (((here & rises) &+ rises) ^ rises) | here | falls | swapped
            var higher = falls | ~(diagonal | rises)
            var lower = diagonal & rises
            if higher & last != 0 { typos += 1 }
            if lower & last != 0 { typos -= 1 }
            higher <<= 1
            lower <<= 1
            rises = lower | ~(diagonal | higher)
            falls = diagonal & higher
            before = here
            fewest = min(fewest, typos)
        }
        return fewest
    }
}
