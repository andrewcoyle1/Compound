//
//  SpreadsheetFile.swift
//  Compound
//
//  One table as a CSV file (RFC 4180), written so that the spreadsheet on this phone opens it: where a
//  comma is the decimal point, the cells are kept apart by semicolons.
//

import Foundation

struct SpreadsheetFile: Equatable, Sendable {

    enum Cell: Equatable, Sendable {
        case text(String?)
        case number(Double?)
        case day(Date)
        case time(Date)

        static func whole(_ value: Int?) -> Cell { .number(value.map(Double.init)) }
    }

    let name: String
    let header: [String]
    let rows: [[Cell]]

    var fileName: String { "\(name).csv" }

    func text(locale: Locale = .current, timeZone: TimeZone = .current) -> String {
        let decimal = locale.decimalSeparator ?? "."
        let separator = decimal == "," ? ";" : ","
        let day = Self.formatter("yyyy-MM-dd", timeZone: timeZone)
        let time = Self.formatter("HH:mm", timeZone: timeZone)
        let lines = [header.map { Self.quoted($0, separator: separator) }] + rows.map { row in
            row.map { cell in
                switch cell {
                case .text(let text): Self.quoted(Self.safe(text ?? ""), separator: separator)
                case .number(let value): Self.number(value, decimal: decimal)
                case .day(let date): day.string(from: date)
                case .time(let date): time.string(from: date)
                }
            }
        }
        return lines.map { $0.joined(separator: separator) }.joined(separator: "\r\n") + "\r\n"
    }

    /// Starts with a byte order mark, without which Excel reads "ñ" wrong.
    func data(locale: Locale = .current, timeZone: TimeZone = .current) -> Data {
        Data([0xEF, 0xBB, 0xBF]) + Data(text(locale: locale, timeZone: timeZone).utf8)
    }

    private static func formatter(_ format: String, timeZone: TimeZone) -> DateFormatter {
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "en_US_POSIX")
        formatter.calendar = Calendar(identifier: .gregorian)
        formatter.timeZone = timeZone
        formatter.dateFormat = format
        return formatter
    }

    /// Two decimals at most, no grouping. Nothing for a figure that isn't known: never a zero.
    private static func number(_ value: Double?, decimal: String) -> String {
        guard let value, value.isFinite else { return "" }
        let rounded = (value * 100).rounded() / 100
        let text = rounded.formatted(
            .number.locale(Locale(identifier: "en_US_POSIX")).grouping(.never).precision(.fractionLength(0...2))
        )
        return text.replacing(".", with: decimal)
    }

    /// A spreadsheet runs text that starts like a formula, and a food's name can come from a stranger.
    private static func safe(_ text: String) -> String {
        guard let first = text.unicodeScalars.first, "=+-@\t\r\n".unicodeScalars.contains(first) else { return text }
        return "'" + text
    }

    private static func quoted(_ text: String, separator: String) -> String {
        guard text.contains(where: { $0 == "\"" || $0.isNewline || String($0) == separator }) else { return text }
        return "\"" + text.replacing("\"", with: "\"\"") + "\""
    }
}
