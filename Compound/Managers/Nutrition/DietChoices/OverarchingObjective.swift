//
//  OverarchingObjective.swift
//  Compound
//

import Foundation

enum OverarchingObjective: Codable, CaseIterable {
    case loseWeight
    case maintain
    case gainWeight
    
    var description: String {
        switch self {
        case .loseWeight:
            String(localized: "Lose weight")
        case .maintain:
            String(localized: "Maintain")
        case .gainWeight:
            String(localized: "Gain weight")
        }
    }
    
    var detailedDescription: String {
        switch self {
        case .loseWeight:
            String(localized: "Goal of losing weight")
        case .maintain:
            String(localized: "Goal of maintaining weight")
        case .gainWeight:
            String(localized: "Goal of gaining weight")
        }
    }
}
