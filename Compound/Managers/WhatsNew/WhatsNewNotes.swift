//
//  WhatsNewNotes.swift
//  Compound
//
//  What changed in each version, from `WhatsNew.json`. Each pull request that changes the app adds its own line there
//  (`docs/specs/swiftui/whats-new.md`), in both languages.
//

import Foundation

/// "1.4.0". The app's own version, compared by number.
struct AppVersion: Comparable, Hashable, Sendable, Codable, CustomStringConvertible {
    private let parts: [Int]

    /// Nil for anything but numbers with dots between them.
    init?(_ text: String) {
        let numbers = text.split(separator: ".", omittingEmptySubsequences: false).map { Int($0) }
        guard !numbers.isEmpty, numbers.allSatisfy({ $0 != nil }) else { return nil }
        let known = numbers.compactMap(\.self)
        parts = known + Array(repeating: 0, count: max(0, 3 - known.count))
    }

    init(from decoder: Decoder) throws {
        let text = try decoder.singleValueContainer().decode(String.self)
        guard let version = Self(text) else {
            throw DecodingError.dataCorrupted(.init(codingPath: decoder.codingPath, debugDescription: "\(text) is not a version"))
        }
        self = version
    }

    func encode(to encoder: Encoder) throws {
        var container = encoder.singleValueContainer()
        try container.encode(description)
    }

    var description: String { parts.map(String.init).joined(separator: ".") }

    static func < (one: Self, other: Self) -> Bool { one.parts.lexicographicallyPrecedes(other.parts) }
}

/// The same words in both of the app's languages.
struct WhatsNewWords: Codable, Equatable, Sendable {
    let english: String
    let spanish: String

    enum CodingKeys: String, CodingKey {
        case english = "en"
        case spanish = "es"
    }

    /// In the language the rest of the app is in.
    var text: String { text(in: Bundle.main.preferredLocalizations.first) }

    func text(in language: String?) -> String { language?.hasPrefix("es") == true ? spanish : english }
}

struct WhatsNewChange: Codable, Equatable, Identifiable, Sendable {

    enum Kind: String, Codable, Sendable { case big, small, fix }

    /// A screen that the change's button opens.
    enum Destination: String, Codable, Sendable {
        case addWidget = "add-widget"
        case social
    }

    let id: String
    let kind: Kind
    /// On the banner: "A lighter day".
    var short: WhatsNewWords?
    let title: WhatsNewWords
    var detail: WhatsNewWords?
    /// "exercise:Barbell Squat", "symbol:calendar" or "drawing:widget". See `WhatsNewPicture`.
    var picture: String?
    var opens: Destination?
}

struct WhatsNewVersion: Codable, Equatable, Identifiable, Sendable {
    let version: AppVersion
    /// "2027-01".
    let date: String
    let changes: [WhatsNewChange]

    var id: AppVersion { version }

    var big: [WhatsNewChange] { changes.filter { $0.kind == .big } }
    var rest: [WhatsNewChange] { changes.filter { $0.kind != .big } }

    /// "January 2027".
    var monthText: String {
        let parts = date.split(separator: "-").compactMap { Int($0) }
        guard parts.count == 2, let day = Calendar(identifier: .gregorian).date(from: DateComponents(year: parts[0], month: parts[1], day: 15))
        else { return date }
        return day.formatted(.dateTime.month(.wide).year())
    }
}

struct WhatsNewNotes: Codable, Equatable, Sendable {
    /// Newest first.
    let versions: [WhatsNewVersion]

    static let empty = WhatsNewNotes(versions: [])

    static func bundled(in bundle: Bundle = .main) throws -> WhatsNewNotes {
        guard let url = bundle.url(forResource: "WhatsNew", withExtension: "json") else { throw CocoaError(.fileNoSuchFile) }
        return try JSONDecoder().decode(WhatsNewNotes.self, from: Data(contentsOf: url))
    }

    /// What someone who had `old` has now. Nil when there is nothing but fixes.
    func news(after old: AppVersion, upTo current: AppVersion) -> WhatsNews? {
        let changes = versions.filter { $0.version > old && $0.version <= current }.flatMap(\.changes)
        guard changes.contains(where: { $0.kind != .fix }) else { return nil }
        // The first in the file is the biggest of its version, and the newest version is first.
        let highlights = Array(changes.filter { $0.kind == .big }.prefix(WhatsNews.mostHighlights))
        let shown = Set(highlights.map(\.id))
        return WhatsNews(highlights: highlights, smaller: changes.filter { !shown.contains($0.id) })
    }
}

/// What changed since somebody last updated.
struct WhatsNews: Equatable, Sendable {
    static let mostHighlights = 3

    let highlights: [WhatsNewChange]
    /// The rest, one line each.
    let smaller: [WhatsNewChange]

    /// "A lighter day, and 2 more".
    var summary: String {
        let all = highlights.isEmpty ? smaller.filter { $0.kind != .fix } : highlights
        guard let first = all.first else { return "" }
        let name = (first.short ?? first.title).text
        return all.count > 1 ? String(localized: "\(name), and \(all.count - 1) more") : name
    }
}
