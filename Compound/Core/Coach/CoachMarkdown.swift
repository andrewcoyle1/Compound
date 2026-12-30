//
//  CoachMarkdown.swift
//  Compound
//

import Foundation

/// The light Markdown the coach writes: bold, italics, headings and lists.
enum CoachMarkdown {

    /// What doesn't pair up shows as it came, except in an answer still being written, where the
    /// end of a bold stretch is yet to come.
    static func text(_ markdown: String, isStreaming: Bool = false) -> AttributedString {
        var lines = markdown.components(separatedBy: "\n").map(line)
        while lines.count > 1, lines.last?.trimmingCharacters(in: .whitespaces).isEmpty == true { lines.removeLast() }
        if isStreaming, let last = lines.last, last.components(separatedBy: "**").count.isMultiple(of: 2) {
            let trimmed = String(last.reversed().drop { $0 == " " }.reversed())
            lines[lines.count - 1] = trimmed.hasSuffix("**") ? String(trimmed.dropLast(2)) : trimmed + "**"
        }
        let joined = lines.joined(separator: "\n")
        var text = (try? AttributedString(markdown: joined, options: .init(interpretedSyntax: .inlineOnlyPreservingWhitespace)))
            ?? AttributedString(joined)
        // The model has no pages to send anyone to.
        text.link = nil
        return text
    }

    /// For VoiceOver.
    static func plainText(_ markdown: String) -> String {
        String(text(markdown).characters)
    }

    /// A line's heading marks and bullets, as they are to be read.
    private static func line(_ text: String) -> String {
        if let heading = text.firstMatch(of: /^\s{0,3}#{1,6}\s+(.*?)\s*#*$/)?.output.1 {
            return heading.isEmpty ? "" : "**\(heading.replacingOccurrences(of: "**", with: ""))**"
        }
        guard let bullet = text.firstMatch(of: /^(\s*)[-*+]\s+(.*)$/)?.output else { return text }
        return "\(bullet.1)•\u{00A0}\(bullet.2)"
    }
}
