//
//  ProgressMetric.swift
//  Compound
//

import SwiftUI

/// How far back Progress looks. One range for the tab and every metric it opens.
enum ProgressRange: String, CaseIterable, Identifiable {
    case fourWeeks = "4w"
    case threeMonths = "3m"
    case year = "1y"

    var id: String { rawValue }

    var days: Int {
        switch self {
        case .fourWeeks: return 28
        case .threeMonths: return 91
        case .year: return 364
        }
    }

    var title: String {
        switch self {
        case .fourWeeks: return String(localized: "4 Weeks")
        case .threeMonths: return String(localized: "3 Months")
        case .year: return String(localized: "Year")
        }
    }

    private static let key = "progress_range"

    static func stored(in defaults: UserDefaults) -> ProgressRange {
        defaults.string(forKey: key).flatMap(ProgressRange.init) ?? .threeMonths
    }

    func store(in defaults: UserDefaults) {
        defaults.set(rawValue, forKey: Self.key)
    }
}

/// One figure that Progress follows.
enum ProgressMetric: Hashable, Identifiable {
    case weight
    /// An exercise, by its template id.
    case lift(String)
    case tape(BodyMeasurementKind)
    case bodyFat
    case expenditure
    case eaten
    case protein
    case steps

    var id: String {
        switch self {
        case .weight: return "weight"
        case .lift(let templateId): return "lift-\(templateId)"
        case .tape(let kind): return "tape-\(kind.rawValue)"
        case .bodyFat: return "body-fat"
        case .expenditure: return "expenditure"
        case .eaten: return "eaten"
        case .protein: return "protein"
        case .steps: return "steps"
        }
    }

    /// Read as a mean over days, and not as where it stands now.
    var isDailyMean: Bool {
        switch self {
        case .eaten, .protein, .steps: return true
        default: return false
        }
    }

    var color: Color {
        switch self {
        case .weight: return Color.Metric.scaleWeight
        case .lift: return Color.Metric.exercises
        case .tape: return Color.Metric.measurements
        case .bodyFat: return Color.Metric.bodyFat
        case .expenditure: return Color.Metric.expenditure
        case .eaten: return .calories
        case .protein: return .protein
        case .steps: return Color.Metric.steps
        }
    }

    var method: MethodInfo? {
        switch self {
        case .weight: return .weightTrend
        case .lift: return .estimatedOneRepMax
        case .expenditure: return .adaptiveExpenditure
        default: return nil
        }
    }

    /// What events call it. An exercise's own name stays out of them.
    var eventName: String {
        if case .lift = self { return "lift" }
        return id
    }
}

/// What a series counts in, as it is stored.
enum ProgressUnit: Equatable {
    case bodyWeight
    /// A lift's estimated one-rep max, by its exercise.
    case load(templateId: String)
    /// The most reps of a set with nothing on the bar.
    case reps
    case length
    case percent
    case kcal
    case grams
    case steps
}

/// Whether a change is a change.
enum ProgressVerdict: Equatable {
    /// Bigger than the figure's own give or take.
    case moved
    /// Inside it.
    case level
    /// Nothing says how much this figure wobbles by itself, so the change is shown and not judged.
    case unjudged
    /// This many more readings before there is a change to show.
    case needs(Int)
}
