//
//  CalendarDayMarker.swift
//  Compound
//
//  Created by Andrew Coyle on 16/09/2026.
//

import Foundation

/// What a day in the week strip and in the calendar is marked with.
enum CalendarDayMarker: Hashable, Sendable {

    /// A number of logged items, on a day with no goal to fill toward.
    case count(Int)

    /// Progress toward a daily goal, drawn as a ring.
    ///
    /// `grace` is how far past `goal` still counts as on target: going over by a little is not worth
    /// saying.
    case goalProgress(value: Double, goal: Double, grace: Double)

    /// How much of the ring is drawn, 0...1. A `count` marker is all or nothing.
    var fraction: Double {
        switch self {
        case .count(let count):
            return count > 0 ? 1 : 0
        case .goalProgress(let value, let goal, _):
            guard goal > 0 else { return 0 }
            return min(max(value / goal, 0), 1)
        }
    }

    /// True once the goal has been reached, whether or not the grace allowance is also used up.
    var isGoalMet: Bool {
        switch self {
        case .count:
            return false
        case .goalProgress(let value, let goal, _):
            return goal > 0 && value >= goal
        }
    }

    /// True once the goal plus its grace allowance has been exceeded.
    var isOverGoal: Bool {
        switch self {
        case .count:
            return false
        case .goalProgress(let value, let goal, let grace):
            return goal > 0 && value > goal + grace
        }
    }

    /// Whether the day has anything on it at all.
    var isEmpty: Bool {
        switch self {
        case .count(let count):
            return count <= 0
        case .goalProgress(let value, _, _):
            return value <= 0
        }
    }

    /// What VoiceOver says the day holds, or nil when it holds nothing. The ring is drawn, not
    /// text, so without this a marked day and an empty one sound the same. It is also the only place that
    /// says a day went over.
    var accessibilityDescription: String? {
        guard !isEmpty else { return nil }
        switch self {
        case .count(let count):
            return count == 1 ? String(localized: "Logged") : String(localized: "\(count) logged")
        case .goalProgress(let value, let goal, _):
            guard goal > 0 else { return String(localized: "Logged") }
            let progress = String(localized: "\(Format.percent(value / goal)) of goal")
            if isOverGoal {
                return "\(progress), \(String(localized: "Over goal"))"
            }
            if isGoalMet {
                return "\(progress), \(String(localized: "Goal met"))"
            }
            return progress
        }
    }
}
