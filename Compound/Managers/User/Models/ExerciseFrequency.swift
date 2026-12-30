//
//  ExerciseFrequency.swift
//  Compound
//

import Foundation

enum ExerciseFrequency: String, CaseIterable, Codable {
    case never = "never"
    case oneToTwo = "1-2"
    case threeToFour = "3-4"
    case fiveToSix = "5-6"
    case daily = "daily"
    
    var description: String {
        switch self {
        case .never:
            return String(localized: "Never")
        case .oneToTwo:
            return String(localized: "1-2 times per week")
        case .threeToFour:
            return String(localized: "3-4 times per week")
        case .fiveToSix:
            return String(localized: "5-6 times per week")
        case .daily:
            return String(localized: "Daily")
        }
    }
}
