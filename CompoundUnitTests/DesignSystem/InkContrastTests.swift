//
//  InkContrastTests.swift
//  CompoundUnitTests
//

import SwiftUI
import Testing
@testable import Compound

/// The small gray words against WCAG's 4.5:1 for small text, on every surface they sit on.
@MainActor
@Suite("Ink contrast")
struct InkContrastTests {

    @Test("The small gray words pass on every surface", arguments: [UIUserInterfaceStyle.light, .dark], [UIAccessibilityContrast.normal, .high])
    func secondaryInkPasses(style: UIUserInterfaceStyle, contrast: UIAccessibilityContrast) {
        let traits = UITraitCollection { mutable in
            mutable.userInterfaceStyle = style
            mutable.accessibilityContrast = contrast
        }
        let ink = components(.inkSecondary, traits)
        let card = components(.surface, traits)
        let canvas = components(.canvas, traits)
        let fill = components(.quietFill, traits)
        let surfaces = [
            "card": card,
            "canvas": canvas,
            "fill on a card": over(fill, card),
            "fill on the canvas": over(fill, canvas),
            "done area": components(.doneArea, traits)
        ]
        for (name, surface) in surfaces {
            let measured = ratio(over(ink, surface), surface)
            #expect(measured >= 4.5, "\(measured) on \(name)")
        }
    }

    // MARK: - WCAG's arithmetic

    /// Red, green, blue and alpha.
    private func components(_ color: Color, _ traits: UITraitCollection) -> [CGFloat] {
        var red: CGFloat = 0
        var green: CGFloat = 0
        var blue: CGFloat = 0
        var alpha: CGFloat = 0
        UIColor(color).resolvedColor(with: traits).getRed(&red, green: &green, blue: &blue, alpha: &alpha)
        return [red, green, blue, alpha]
    }

    /// One color laid on an opaque one.
    private func over(_ top: [CGFloat], _ bottom: [CGFloat]) -> [CGFloat] {
        (0..<3).map { top[3] * top[$0] + (1 - top[3]) * bottom[$0] } + [1]
    }

    private func luminance(_ color: [CGFloat]) -> CGFloat {
        let linear = color.prefix(3).map { $0 <= 0.04045 ? $0 / 12.92 : pow(($0 + 0.055) / 1.055, 2.4) }
        return 0.2126 * linear[0] + 0.7152 * linear[1] + 0.0722 * linear[2]
    }

    private func ratio(_ one: [CGFloat], _ other: [CGFloat]) -> CGFloat {
        let (high, low) = (max(luminance(one), luminance(other)), min(luminance(one), luminance(other)))
        return (high + 0.05) / (low + 0.05)
    }
}
