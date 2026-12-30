//
//  CalorieDistribution.swift
//  Compound
//

import Foundation

enum CalorieDistribution: String, CaseIterable, Identifiable {
    case even
    case varied
    
    var id: String { rawValue }
    
    var description: String {
        switch self {
        case .even:
            return String(localized: "Distribute Evenly")
        case .varied:
            return String(localized: "Vary By Day")
        }
    }
    
    var detailedDescription: String {
        switch self {
        case .even:
            return String(localized: "Distribute calories evenly across all days of the week.")
        case .varied:
            return String(localized: "One higher day for each training day in your program, spread through the week, and lower days in between. The weekly total stays the same.")
        }
    }
}

extension CalorieDistribution {

    /// `workoutTemplates` is the mesocycle's weekly cycle — `SocialPresenter.todaysScheduledItem`
    /// indexes it by weekday, and a template with no exercises is a rest day — so the training days
    /// are the templates that have exercises.
    static func trainingDays(in mesocycle: Mesocycle) -> Int {
        mesocycle.workoutTemplates.filter { !$0.exercises.isEmpty }.count
    }

    /// Three training days a week or fewer: even. Four or more: varied, to bias carbs to training
    /// days. No mesocycle counts as no training days. Shared by this screen's prefill and the
    /// "Use Recommended Plan" shortcut, so the two cannot disagree.
    static func recommended(for mesocycle: Mesocycle?) -> CalorieDistribution {
        (mesocycle.map(trainingDays(in:)) ?? 0) <= 3 ? .even : .varied
    }
}
