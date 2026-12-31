//
//  OFFNutrimentsDTO.swift
//  Compound
//
//  Created by Andrew Coyle on 12/03/2026.
//

import Foundation

/// A product's `nutriments` object: every numeric `<name>_100g` field, keyed by `<name>`. OFF has
/// dozens of optional names (and spells several B vitamins two ways), so they are kept as a
/// dictionary and read through `OFFProductDTO.nutrientTable` rather than one property each.
struct OFFNutrimentsDTO: Decodable {
    let per100g: [String: Double]

    init(per100g: [String: Double]) {
        self.per100g = per100g
    }

    init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: AnyKey.self)
        var values: [String: Double] = [:]
        for key in container.allKeys where key.stringValue.hasSuffix("_100g") {
            // A few products carry a number as text, or a string such as "" that is no number.
            if let value = container.looseNumber(forKey: key) {
                values[String(key.stringValue.dropLast("_100g".count))] = value
            }
        }
        per100g = values
    }

    private struct AnyKey: CodingKey {
        let stringValue: String
        var intValue: Int? { nil }
        init(stringValue: String) { self.stringValue = stringValue }
        init?(intValue: Int) { nil }
    }
}

extension KeyedDecodingContainer {
    /// A number, or a number written as text, as Open Food Facts sends some of them. Anything else is `nil`,
    /// and never fails the product it is in.
    func looseNumber(forKey key: Key) -> Double? {
        // Silent: a field that is neither is one the product doesn't have.
        let value = (try? decode(Double.self, forKey: key)) ?? (try? decode(String.self, forKey: key)).flatMap {
            Double($0.trimmingCharacters(in: .whitespacesAndNewlines))
        }
        return value.flatMap { $0.isFinite ? $0 : nil }
    }
}
