//
//  MeasurementUnits.swift
//  Compound
//

import Foundation

enum UnitOfLength {
    case centimeters
    case inches
}

enum UnitOfWeight: String, PickableUnit {
    
    var id: String { self.rawValue }
    case kilograms
    case pounds
    
    var name: String {
        switch self {
        case .kilograms: return String(localized: "Kilograms")
        case .pounds: return String(localized: "Pounds")
        }
    }
    
    var acronym: String {
        switch self {
        case .kilograms: return "kg"
        case .pounds: return "lb"
        }
    }
    
}
