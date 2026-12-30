//
//  ActivityLevel.swift
//  Compound
//

import Foundation

enum ActivityLevel: String, CaseIterable, Codable {
    case sedentary = "sedentary"
    case light = "light"
    case moderate = "moderate"
    case active = "active"
    case veryActive = "very_active"
    
    var description: String {
        switch self {
        case .sedentary:
            return String(localized: "Sedentary")
        case .light:
            return String(localized: "Light Activity")
        case .moderate:
            return String(localized: "Moderate Activity")
        case .active:
            return String(localized: "Active")
        case .veryActive:
            return String(localized: "Very Active")
        }
    }
    
    var detailDescription: String {
        switch self {
        case .sedentary:
            return String(localized: "Desk job, minimal walking, little or no exercise")
        case .light:
            return String(localized: "Light walking and some daily activity, or a desk job with a few workouts a week")
        case .moderate:
            return String(localized: "Regular walking or standing work, with regular workouts")
        case .active:
            return String(localized: "Active lifestyle or manual work, plus training")
        case .veryActive:
            return String(localized: "Physically demanding work or hard training most days")
        }
    }
}
