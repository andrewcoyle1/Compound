//
//  PlanLook.swift
//  Compound
//

import SwiftUI

/// The colors a plan can have, and the look one starts with.
enum PlanLook {

    static let colours: [Color] = [.red, .blue, .yellow, .green, .orange, .purple, .primary]

    /// Older apps draw a plan's icon, so one is always written.
    static let icon = "flag.pattern.checkered"

    static var firstHex: String { hex(.red) }

    /// The light one: the system's colors change in dark mode, and a saved one can't.
    static func hex(_ colour: Color) -> String {
        Color(uiColor: UIColor(colour).resolvedColor(with: UITraitCollection(userInterfaceStyle: .light))).asHex()
    }

    /// Whether `hex` is this color. An older app could save the dark one, which is the same color to the person.
    static func isColour(_ colour: Color, _ hex: String) -> Bool {
        [UIUserInterfaceStyle.light, .dark].contains { style in
            let shown = Color(uiColor: UIColor(colour).resolvedColor(with: UITraitCollection(userInterfaceStyle: style))).asHex()
            return shown.caseInsensitiveCompare(hex) == .orderedSame
        }
    }

    /// Read out in place of the color.
    static func name(of colour: Color) -> String {
        switch colour {
        case .primary: return String(localized: "Default")
        case .red: return String(localized: "Red")
        case .orange: return String(localized: "Orange")
        case .yellow: return String(localized: "Yellow")
        case .green: return String(localized: "Green")
        case .blue: return String(localized: "Blue")
        case .purple: return String(localized: "Purple")
        default: return String(localized: "Color")
        }
    }
}
