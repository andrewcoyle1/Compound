//
//  PreferredDiet.swift
//  Compound
//

import Foundation

enum PreferredDiet: String, CaseIterable, Identifiable {
    case balanced
    case lowFat
    case lowCarb
    case keto

    var id: String { rawValue }
    
    var description: String {
        switch self {
        case .balanced:
            return String(localized: "Balanced")
        case .lowFat:
            return String(localized: "Low Fat")
        case .lowCarb:
            return String(localized: "Low Carb")
        case .keto:
            return String(localized: "Keto")
        }
    }
    
    var detailedDescription: String {
        switch self {
        case .balanced:
            return String(localized: "30% of calories from fat, with carbs making up the rest.")
        case .lowFat:
            return String(localized: "20% of calories from fat, the lowest guidelines advise, so more carbs.")
        case .lowCarb:
            return String(localized: "20% of calories from carbs, with fat making up the rest.")
        case .keto:
            return String(localized: "About 30 g of carbs a day, with fat making up the rest.")
        }
    }
}
