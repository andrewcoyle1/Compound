//
//  CoachBlock.swift
//  Compound
//
//  What the coach drew under an answer, as `coachChat` stores and streams it. `CoachDrawing` reads
//  it into something this app can draw. See "Generative UI" in docs/specs/ai-coach.md.
//

import Foundation

struct CoachBlock: Codable, Equatable, Identifiable, Sendable {
    let surfaceId: String
    let kind: String
    /// The day its figures are from, as `yyyy-MM-dd`.
    let asOf: String
    /// The same in words, for VoiceOver and for a block this app can't draw.
    let fallback: String
    /// A2UI messages, kept as they came.
    let messages: [CoachJSON]

    var id: String { surfaceId }

    enum CodingKeys: String, CodingKey {
        case surfaceId, kind, fallback, messages
        case asOf = "as_of"
    }

    /// A streamed block spells the date `asOf`, and the saved chat `as_of`.
    private enum StreamedKeys: String, CodingKey {
        case asOf
    }
}

extension CoachBlock {
    init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        surfaceId = try container.decode(String.self, forKey: .surfaceId)
        kind = try container.decode(String.self, forKey: .kind)
        fallback = try container.decode(String.self, forKey: .fallback)
        messages = try container.decode([CoachJSON].self, forKey: .messages)
        if let stored = try container.decodeIfPresent(String.self, forKey: .asOf) {
            asOf = stored
        } else {
            asOf = try decoder.container(keyedBy: StreamedKeys.self).decode(String.self, forKey: .asOf)
        }
    }
}

/// A list that leaves out the elements it can't read, so one bad block doesn't lose the chat.
struct ReadableList<Element: Decodable & Sendable>: Decodable, Sendable {
    let elements: [Element]

    private struct Attempt: Decodable {
        let element: Element?

        init(from decoder: Decoder) throws {
            element = try? Element(from: decoder)
        }
    }

    init(from decoder: Decoder) throws {
        elements = try [Attempt](from: decoder).compactMap(\.element)
    }
}

/// Any JSON value. Whole numbers and fractions stay apart, so a document is written back as it was.
enum CoachJSON: Codable, Equatable, Sendable {
    case null
    case bool(Bool)
    case integer(Int)
    case number(Double)
    case string(String)
    case array([CoachJSON])
    case object([String: CoachJSON])

    init(from decoder: Decoder) throws {
        let container = try decoder.singleValueContainer()
        if container.decodeNil() {
            self = .null
        } else if let value = try? container.decode(Bool.self) {
            self = .bool(value)
        } else if let value = try? container.decode(Int.self) {
            self = .integer(value)
        } else if let value = try? container.decode(Double.self) {
            self = .number(value)
        } else if let value = try? container.decode(String.self) {
            self = .string(value)
        } else if let value = try? container.decode([CoachJSON].self) {
            self = .array(value)
        } else {
            self = .object(try container.decode([String: CoachJSON].self))
        }
    }

    func encode(to encoder: Encoder) throws {
        var container = encoder.singleValueContainer()
        switch self {
        case .null: try container.encodeNil()
        case .bool(let value): try container.encode(value)
        case .integer(let value): try container.encode(value)
        case .number(let value): try container.encode(value)
        case .string(let value): try container.encode(value)
        case .array(let value): try container.encode(value)
        case .object(let value): try container.encode(value)
        }
    }
}
