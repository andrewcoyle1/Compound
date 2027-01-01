//
//  ContractJSON.swift
//  CompoundUnitTests
//

import FirebaseFirestore
import Foundation

// MARK: - Tagged JSON <-> Firestore values

/// Converts between fixture JSON and the `[String: Any]` Firestore's coders read and write, and
/// compares the results strictly: a Bool is not an Int, and an Int is not a Double.
enum ContractJSON {
    static let timestampTag = "$timestamp"
    /// Tags a Double JSON cannot hold: `{"$double": "NaN"}`, `"Infinity"` or `"-Infinity"`. Only
    /// legacy inputs use it, for the values `NutrientMap` drops.
    static let doubleTag = "$double"

    enum ContractError: Error { case badTimestamp(String), unsupported(String) }

    /// Fixture JSON to Firestore values: each tagged timestamp becomes a `Timestamp`.
    static func firestore(_ json: [String: Any]) throws -> [String: Any] {
        try json.mapValues(firestoreValue)
    }

    private static func firestoreValue(_ json: Any) throws -> Any {
        if let map = json as? [String: Any] {
            if map.count == 1, let iso = map[timestampTag] as? String {
                let (seconds, nanos) = try timestampParts(iso)
                return Timestamp(seconds: seconds, nanoseconds: nanos)
            }
            if map.count == 1, let raw = map[doubleTag] as? String {
                guard ["NaN", "Infinity", "-Infinity"].contains(raw), let value = Double(raw) else {
                    throw ContractError.unsupported(raw)
                }
                return value
            }
            return try map.mapValues(firestoreValue)
        }
        if let array = json as? [Any] { return try array.map(firestoreValue) }
        return json
    }

    /// Firestore values to fixture JSON: each `Timestamp` becomes a tag, to the millisecond.
    static func tagged(_ firestore: [String: Any]) throws -> [String: Any] {
        try firestore.mapValues(taggedValue)
    }

    private static func taggedValue(_ value: Any) throws -> Any {
        switch value {
        case let timestamp as Timestamp: return [timestampTag: iso(timestamp)]
        // Firestore.Encoder passes a Date through; the SDK makes it a Timestamp on write.
        case let date as Date: return [timestampTag: iso(Timestamp(date: date))]
        case let map as [String: Any]: return try map.mapValues(taggedValue)
        case let array as [Any]: return try array.map(taggedValue)
        case is NSNull, is NSNumber, is String: return value
        default: throw ContractError.unsupported("\(type(of: value))")
        }
    }

    /// "2026-01-02T03:04:05.123Z" to whole seconds and nanoseconds, without passing through a Double.
    static func timestampParts(_ iso: String) throws -> (Int64, Int32) {
        let parts = iso.split(separator: ".", maxSplits: 1)
        guard iso.hasSuffix("Z"), parts.count == 2,
              let base = baseFormatter.date(from: String(parts[0]) + "Z") else { throw ContractError.badTimestamp(iso) }
        let fraction = parts[1].dropLast()
        guard fraction.count == 3, let millis = Int32(fraction) else { throw ContractError.badTimestamp(iso) }
        return (Int64(base.timeIntervalSince1970), millis * 1_000_000)
    }

    private static func iso(_ timestamp: Timestamp) -> String {
        var seconds = timestamp.seconds
        var millis = (Int64(timestamp.nanoseconds) + 500_000) / 1_000_000
        if millis == 1000 { seconds += 1; millis = 0 }
        let base = baseFormatter.string(from: Date(timeIntervalSince1970: TimeInterval(seconds)))
        return String(base.dropLast()) + String(format: ".%03lldZ", millis)
    }

    private static let baseFormatter: ISO8601DateFormatter = {
        let formatter = ISO8601DateFormatter()
        formatter.formatOptions = [.withInternetDateTime]
        formatter.timeZone = TimeZone(identifier: "UTC")
        return formatter
    }()

    /// A JSON value with its type kept, for strict equality.
    indirect enum Value: Equatable {
        case null, bool(Bool), int(Int64), double(Double), string(String), array([Value]), map([String: Value])
        /// Anything JSON cannot hold, named by type so it never compares equal to a real value.
        case other(String)

        init(_ any: Any) {
            switch any {
            case let map as [String: Any]: self = .map(map.mapValues(Value.init))
            case let array as [Any]: self = .array(array.map(Value.init))
            case let string as String: self = .string(string)
            case let number as NSNumber:
                if CFGetTypeID(number) == CFBooleanGetTypeID() {
                    self = .bool(number.boolValue)
                } else if number is NSDecimalNumber || ["f", "d"].contains(String(cString: number.objCType)) {
                    self = .double(number.doubleValue)
                } else {
                    self = .int(number.int64Value)
                }
            case is NSNull: self = .null
            default: self = .other(String(describing: type(of: any)))
            }
        }
    }
}
