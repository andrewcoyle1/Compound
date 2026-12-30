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
}
