//
//  YourPlanDraft.swift
//  Compound
//

import Foundation

/// Every choice behind the plan, as it stands on the screen.
struct YourPlanDraft: Equatable {
    var objective: OverarchingObjective
    var targetKg: Double
    var rateKg: Double
    /// Measured from today's weight, not from where the goal began.
    var startsFresh = false
    var protein: ProteinIntake
    var diet: PreferredDiet
    var distribution: CalorieDistribution
    var highDays: [Int]?

    init(goal: WeightGoal?, plan: DietPlan?, weightKg: Double) {
        if let goal, goal.status == .active {
            objective = goal.objective
            targetKg = goal.objective == .maintain ? weightKg : goal.targetWeightKg
            rateKg = goal.objective == .maintain ? 0 : abs(goal.weeklyChangeKg)
        } else {
            objective = .maintain
            targetKg = weightKg
            rateKg = 0
        }
        let choices = plan.map(DietPlanDelegate.init(plan:))
        protein = choices?.proteinIntake ?? .moderate
        diet = choices?.preferredDiet ?? .balanced
        distribution = choices?.calorieDistribution ?? .even
        highDays = choices?.highDays
    }

    /// Whether the goal, and so the calories, are other than they were.
    func hasOtherGoal(than old: YourPlanDraft) -> Bool {
        startsFresh || objective != old.objective || targetKg != old.targetKg || rateKg != old.rateKg
    }

    /// Minus for losing.
    var signedRateKg: Double {
        switch objective {
        case .loseWeight: return -rateKg
        case .maintain: return 0
        case .gainWeight: return rateKg
        }
    }

    func choices(floor: CalorieFloor) -> DietPlanDelegate {
        DietPlanDelegate(
            preferredDiet: diet,
            calorieFloor: floor,
            calorieDistribution: distribution,
            proteinIntake: protein,
            isFromSettings: true,
            highDays: distribution == .varied ? highDays : nil
        )
    }
}

/// The sum the plan is: what you burn, less or plus what the goal takes.
struct YourPlanSum: Equatable {
    let burnKcal: Int
    let eatKcal: Int
    let day: DailyMacroTarget

    /// Over nothing for eating less than you burn.
    var lessKcal: Int { burnKcal - eatKcal }

    /// The calories are the mean of the week, and so are the grams.
    init(burnKcal: Double, days: [DailyMacroTarget]) {
        self.burnKcal = Int(burnKcal.rounded())
        day = days.average ?? DailyMacroTarget(calories: 0, proteinGrams: 0, carbGrams: 0, fatGrams: 0)
        eatKcal = Int(day.calories.rounded())
    }

    /// Kilograms a week the difference comes to, minus for losing.
    var weeklyChangeKg: Double {
        -Double(lessKcal) * 7 / EnergyDensity.conventionalKcalPerKg
    }
}

/// A limit that holds the calories above what the pace asks for.
enum YourPlanLimit: Equatable {
    /// The lowest target the plan writes.
    case floor(kcal: Int)
    /// A quarter less than you burn.
    case quarter
}
