//
//  ProteinIntake.swift
//  Compound
//

import Foundation

enum ProteinIntake: String, CaseIterable, Identifiable {
    case low
    case moderate
    case high
    case veryHigh
    
    var id: String { rawValue }
    
    var description: String {
        switch self {
        case .low:
            return String(localized: "Low")
        case .moderate:
            return String(localized: "Moderate")
        case .high:
            return String(localized: "High")
        case .veryHigh:
            return String(localized: "Very High")
        }
    }
    
    var detailedDescription: String {
        switch self {
        case .low:
            return String(localized: "1.6 g per kg a day: where the benefit for muscle levels off for most people.")
        case .moderate:
            return String(localized: "2.0 g per kg a day: a margin above that for people who train hard.")
        case .high:
            return String(localized: "2.2 g per kg a day: the top of the range studies support for building muscle.")
        case .veryHigh:
            return String(localized: "2.6 g per kg a day: for lean lifters cutting hard. No guideline recommends this much for everyone.")
        }
    }
}
