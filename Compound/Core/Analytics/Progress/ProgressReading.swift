//
//  ProgressReading.swift
//  Compound
//

import Foundation

/// The logs every Progress screen reads.
@MainActor
protocol ProgressReading {
    var currentUser: UserModel? { get }
    var bodyMeasurements: [BodyMeasurementEntry] { get }
    var workoutSessions: [WorkoutSessionModel] { get }
    var userMeals: [MealLogModel] { get }
    var stepsHistory: [StepsModel] { get }
    var expenditureHistory: [ExpenditureEstimate] { get }
    var foodDays: FoodDays { get }
    var analyticsSettings: AnalyticsSettings { get }
    func getPreference(templateId: String) -> ExerciseUnitPreference
}

extension ProgressReading {
    func progressReader(range: ProgressRange, now: Date = Date(), calendar: Calendar = .current) -> ProgressReader {
        ProgressReader(
            now: now,
            calendar: calendar,
            range: range,
            measurements: bodyMeasurements,
            sessions: workoutSessions,
            meals: userMeals,
            steps: stepsHistory,
            expenditure: expenditureHistory,
            food: foodDays
        )
    }

    var progressFigures: ProgressFigures {
        ProgressFigures(
            weightUnit: currentUser?.submittedWeightUnitPreference ?? .kilograms,
            lengthUnit: currentUser?.submittedLengthUnitPreference ?? .centimeters,
            loadUnit: { getPreference(templateId: $0).weightUnit }
        )
    }
}

extension AnalyticsSettings {
    /// Kept among the hidden sections, so that every device agrees and no stored field is new. The
    /// sections' own switches leave ids they don't know alone.
    private static let weightId = "scale_weight"

    var isWeightHidden: Bool {
        get { hiddenSectionIds.contains(Self.weightId) }
        set {
            hiddenSectionIds.removeAll { $0 == Self.weightId }
            if newValue { hiddenSectionIds.append(Self.weightId) }
        }
    }

    /// Whether the person has turned a figure's section off for the tab. It stays under Everything You Track.
    func hides(_ metric: ProgressMetric) -> Bool {
        switch metric {
        case .weight: return isWeightHidden
        case .lift: return !isVisible(.exercises)
        case .tape, .bodyFat: return !isVisible(.bodyMetrics)
        case .expenditure: return !isVisible(.insightsAndAnalytics)
        case .eaten, .protein: return !isVisible(.nutrition)
        case .steps: return false
        }
    }
}
