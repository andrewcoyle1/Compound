//
//  NutritionPresenter+Twins.swift
//  Compound
//

import Foundation

extension NutritionPresenter {
    /// Two of the day's meals that look like one logged twice, until somebody answers.
    var twin: MealTwin? {
        _ = answeredTwins
        let both = Set(defaults.stringArray(forKey: Self.bothKey) ?? [])
        return MealTwin.all(in: mealsForSelectedDate).first { !both.contains($0.id) }
    }

    /// Its space stays, to put it back from.
    func onRemoveTwinPressed(_ twin: MealTwin) {
        deleteMeal(twin.extra)
    }

    func onHadBothPressed(_ twin: MealTwin) {
        defaults.set((defaults.stringArray(forKey: Self.bothKey) ?? []) + [twin.id], forKey: Self.bothKey)
        answeredTwins += 1
    }

    private static let bothKey = "meals_had_both"
}
