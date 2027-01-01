//
//  SiriPhrasesTests.swift
//  CompoundUnitTests
//
//  What people say to Siri, in Spanish. The phrases aren't in the string catalog: App Intents reads
//  them from `AppShortcuts.strings`, by the English phrase, and a phrase that is missing there can only
//  be said in English.
//

import Foundation
import Testing
@testable import Compound

struct SiriPhrasesTests {

    /// The phrases in the source, written as App Intents writes its keys.
    private func phrases() throws -> [String] {
        let file = URL(fileURLWithPath: #filePath)
            .deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent()
            .appendingPathComponent("Compound/Managers/AppIntents/DialedInAppIntents.swift")
        let source = try String(contentsOf: file, encoding: .utf8)
        return source.matches(of: /phrases: \[([^\]]*)\]/)
            .flatMap { $0.1.split(separator: "\n") }
            .map { $0.trimmingCharacters(in: CharacterSet(charactersIn: " ,\"")) }
            .filter { !$0.isEmpty }
            .map {
                $0.replacingOccurrences(of: #"\(.applicationName)"#, with: "${applicationName}")
                    .replacingOccurrences(of: #"\(\.$workout)"#, with: "${workout}")
            }
    }

    private func spanish() throws -> [String: String] {
        let url = try #require(Bundle.main.url(forResource: "AppShortcuts", withExtension: "strings", subdirectory: nil, localization: "es"))
        let strings = try PropertyListSerialization.propertyList(from: Data(contentsOf: url), format: nil)
        return try #require(strings as? [String: String])
    }

    @Test func everyPhraseCanBeSaidInSpanish() throws {
        let phrases = try phrases()
        #expect(phrases.count == 9)
        #expect(try Set(spanish().keys) == Set(phrases))
    }

    /// Siri refuses a phrase without the app's name, and one that lost its workout would start nothing.
    @Test func theSpanishKeepsWhatIsFilledIn() throws {
        for (english, spanish) in try spanish() {
            for blank in ["${applicationName}", "${workout}"] {
                #expect(spanish.contains(blank) == english.contains(blank), "\(english)")
            }
        }
    }
}
