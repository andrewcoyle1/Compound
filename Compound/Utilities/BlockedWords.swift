//
//  BlockedWords.swift
//  Compound
//
//  Slurs and threats that can't go where other people read them: comments, usernames, names
//  and challenge titles. Everyday swearing is left alone, and so are words that
//  are also names. Blocking and reporting deal with the rest.
//

import Foundation

enum BlockedWords {

    /// ROT13, so that the file doesn't spell them out. `decoded` reads them back. English and Spanish, lowercase,
    /// without accents.
    private static let encodedWords = [
        "avttre", "avttn", "snttbg", "snt", "genaal", "xvxr", "fcvp", "puvax", "tbbx", "jrgonpx", "ornare",
        "enturnq", "gbjryurnq", "cnxv", "ergneq", "ergneqrq", "encvfg", "encr", "crqbcuvyr", "crqbsvyb", "znevpba",
        "fhqnpn", "artengn", "geniryb", "ivbynqbe"
    ]

    private static let encodedPhrases = [
        "xvyy lbhefrys", "xlf", "unat lbhefrys", "zngngr gh", "fhvpvqngr"
    ]

    private static let words = Set(encodedWords.map(decoded))
    private static let phrases = encodedPhrases.map { " \(decoded($0)) " }

    /// Whole words only, so that a word which merely holds one is fine. Digits standing in for letters are read
    /// as the letters.
    static func contains(in text: String) -> Bool {
        let plain = text.folding(options: [.diacriticInsensitive, .caseInsensitive, .widthInsensitive], locale: Locale(identifier: "en_US_POSIX"))
            .lowercased()
        return [plain, String(plain.map { standIns[$0] ?? $0 })].contains(where: isBlocked)
    }

    private static func isBlocked(_ text: String) -> Bool {
        let parts = text.split { !$0.isLetter }.map(String.init)
        if parts.contains(where: { words.contains($0) || ($0.hasSuffix("s") && words.contains(String($0.dropLast()))) }) { return true }
        let sentence = " \(parts.joined(separator: " ")) "
        return phrases.contains { sentence.contains($0) }
    }

    private static let standIns: [Character: Character] = ["0": "o", "1": "i", "3": "e", "4": "a", "5": "s", "7": "t", "@": "a", "$": "s"]

    private static func decoded(_ text: String) -> String {
        String(String.UnicodeScalarView(text.unicodeScalars.map { scalar in
            guard ("a"..."z").contains(scalar) else { return scalar }
            return UnicodeScalar(UInt8(97 + (scalar.value - 97 + 13) % 26))
        }))
    }

    // MARK: - What people are told

    static var title: String { String(localized: "Choose Other Words") }
    static var detail: String { String(localized: "This has a word that isn’t allowed where other people can read it.") }
}
