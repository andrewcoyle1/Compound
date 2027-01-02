//
//  StoredWord.swift
//  Compound
//

/// One of a fixed set of words in a stored document. A word that only a newer version knows is kept as it was written, so
/// that the document still opens here and a save from here doesn't change it.
enum StoredWord<Known: RawRepresentable & Hashable & Sendable>: Codable, Hashable, Sendable where Known.RawValue == String {
    case known(Known)
    case newer(String)

    init(_ known: Known) {
        self = .known(known)
    }

    init(from decoder: Decoder) throws {
        let word = try decoder.singleValueContainer().decode(String.self)
        self = Known(rawValue: word).map(Self.known) ?? .newer(word)
    }

    func encode(to encoder: Encoder) throws {
        var container = encoder.singleValueContainer()
        try container.encode(rawValue)
    }

    var known: Known? {
        if case .known(let known) = self { known } else { nil }
    }

    var rawValue: String {
        switch self {
        case .known(let known): known.rawValue
        case .newer(let word): word
        }
    }
}
