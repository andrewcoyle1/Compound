//
//  BySport.swift
//  Compound
//

/// A value for each of the three sports.
struct BySport<Value> {
    var swim: Value
    var ride: Value
    var run: Value

    subscript(sport: PlanSport) -> Value {
        get {
            switch sport {
            case .swim: swim
            case .ride: ride
            case .run: run
            }
        }
        set {
            switch sport {
            case .swim: swim = newValue
            case .ride: ride = newValue
            case .run: run = newValue
            }
        }
    }

    static func each(_ value: (PlanSport) -> Value) -> Self {
        Self(swim: value(.swim), ride: value(.ride), run: value(.run))
    }
}

extension BySport where Value: AdditiveArithmetic {
    var total: Value { swim + ride + run }
}

extension BySport: Sendable where Value: Sendable {}
extension BySport: Equatable where Value: Equatable {}
extension BySport: Hashable where Value: Hashable {}
extension BySport: Encodable where Value: Encodable {}
extension BySport: Decodable where Value: Decodable {}
