//
//  PhotoReader.swift
//  Compound
//

import UIKit
import Vision

/// Finds a barcode or a label's words in a photo, on the device. Each is a closure so that a test can answer.
struct PhotoReader {
    var barcode: @MainActor (UIImage) async -> String? = { image in
        guard let image = image.cgImage else { return nil }
        // Silent: a photo that can't be read is one with nothing in it, and the scanner says so.
        let found = try? await DetectBarcodesRequest().perform(on: image)
        return found?.compactMap(\.payloadString).first { !$0.isEmpty }
    }

    var text: @MainActor (UIImage) async -> String? = { image in
        guard let image = image.cgImage else { return nil }
        // Silent: as above.
        let found = try? await RecognizeTextRequest().perform(on: image)
        return found?.compactMap { $0.topCandidates(1).first?.string }.joined(separator: "\n")
    }

    /// The same, with what is on one line of the page on one line here: a plan's sets are often in a column
    /// of their own.
    var rows: @MainActor (UIImage) async -> String? = { image in
        guard let image = image.cgImage else { return nil }
        // Silent: as above.
        guard let found = try? await RecognizeTextRequest().perform(on: image) else { return nil }
        let pieces = found.compactMap { piece in
            piece.topCandidates(1).first.map { TextPiece(text: $0.string, frame: piece.boundingBox.cgRect) }
        }
        return TextPiece.lines(pieces).joined(separator: "\n")
    }
}

/// Some words and where they are on the page, from its bottom left corner.
struct TextPiece: Equatable {
    let text: String
    let frame: CGRect

    /// From the top down, and across. Two pieces share a line when the middle of one is beside the other.
    static func lines(_ pieces: [TextPiece]) -> [String] {
        var lines: [[TextPiece]] = []
        for piece in pieces.sorted(by: { $0.frame.midY > $1.frame.midY }) {
            if let first = lines.last?.first, abs(first.frame.midY - piece.frame.midY) < min(first.frame.height, piece.frame.height) / 2 {
                lines[lines.count - 1].append(piece)
            } else {
                lines.append([piece])
            }
        }
        return lines.map { $0.sorted { $0.frame.minX < $1.frame.minX }.map(\.text).joined(separator: " ") }
    }
}
