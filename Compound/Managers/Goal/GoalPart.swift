//
//  GoalPart.swift
//  Compound
//
//  A quarter, half and three quarters of the way to a goal weight, up or down. The rules are in
//  `docs/specs/swiftui/little-wins.md`.
//

import Foundation

enum GoalPart: Int, CaseIterable, Comparable {
    case quarter = 1, half, threeQuarters

    var share: Double { Double(rawValue) / Double(Self.allCases.count + 1) }

    static func < (one: GoalPart, other: GoalPart) -> Bool { one.rawValue < other.rawValue }

    var title: String {
        switch self {
        case .quarter: String(localized: "A quarter of the way")
        case .half: String(localized: "Halfway there")
        case .threeQuarters: String(localized: "Three quarters of the way")
        }
    }
}

extension WeightGoal {
    /// A shorter way has no parts: a quarter of it is within what the trend can tell. Compound's own choice.
    static let shortestWithPartsKg = 2.0
    /// Nothing is said to someone going faster than this many times the pace they picked. Compound's own choice.
    static let fastestForParts = 1.25

    /// How much of the way the trend has covered, and how long the way is.
    func covered(weighIns: [BodyMeasurementEntry], calendar: Calendar = .current) -> (kilograms: Double, total: Double)? {
        let total = abs(targetWeightKg - startingWeightKg)
        guard status == .active, let left = distancesLeft(weighIns: weighIns, calendar: calendar).last?.kilograms else { return nil }
        return (total - left, total)
    }

    /// The furthest part the trend is at. Nil once the goal is reached, which has a screen of its own.
    func part(weighIns: [BodyMeasurementEntry], now: Date, calendar: Calendar = .current) -> GoalPart? {
        guard let covered = covered(weighIns: weighIns, calendar: calendar), covered.total >= Self.shortestWithPartsKg,
              !isReached(weighIns: weighIns, calendar: calendar) else { return nil }
        let weeks = now.timeIntervalSince(createdAt) / (7 * 86_400)
        guard covered.kilograms <= abs(weeklyChangeKg) * weeks * Self.fastestForParts else { return nil }
        return GoalPart.allCases.last { covered.kilograms >= $0.share * covered.total }
    }
}

/// Which part was told last, on this phone. Going back is never mentioned, and no part is told twice.
struct GoalPartRecord: Codable, Equatable {
    var part: Int
    var day: String
    var isClosed = false

    private static func key(_ goal: WeightGoal) -> String {
        // An older goal's id is its owner's, whichever goal it is.
        "goal_part_\(goal.id)_\(Int(goal.createdAt.timeIntervalSince1970))"
    }

    static func read(for goal: WeightGoal, in defaults: UserDefaults) -> GoalPartRecord? {
        defaults.data(forKey: key(goal)).flatMap { try? JSONDecoder().decode(GoalPartRecord.self, from: $0) }
    }

    func save(for goal: WeightGoal, in defaults: UserDefaults) {
        guard let data = try? JSONEncoder().encode(self) else { return }
        defaults.set(data, forKey: Self.key(goal))
    }
}
