//
//  AddMealPresenter+Figures.swift
//  Compound
//

import Foundation

extension AddMealPresenter {

    // MARK: - The day

    /// What the day already holds, without this meal.
    private var otherMeals: [MealLogModel] {
        // Silent: local read for a preview; empty is the fallback.
        let logged = (try? interactor.getMeals(for: mealLog.dayKey)) ?? []
        return logged.filter { $0.mealId != mealLog.mealId }
    }

    /// The day's macros before the plate, and what the plate would add.
    var eaten: MacroBars.Amounts { Self.amounts(otherMeals) }
    var adding: MacroBars.Amounts { Self.amounts([mealLog]) }

    private static func amounts(_ meals: [MealLogModel]) -> MacroBars.Amounts {
        MacroBars.Amounts(
            protein: meals.reduce(0) { $0 + $1.totalProteinGrams },
            carbs: meals.reduce(0) { $0 + $1.totalCarbGrams },
            fat: meals.reduce(0) { $0 + $1.totalFatGrams }
        )
    }

    /// What the day would have left with the plate logged.
    var figure: MealDay.Figure {
        MealDay.figure(
            eaten: otherMeals.reduce(mealLog.totalCalories) { $0 + $1.totalCalories },
            target: dailyTarget?.calories
        )
    }

    var dailyTarget: DailyMacroTarget? {
        interactor.currentDietPlan?.target(on: mealLog.date)
    }

    var macrosShown: MacroBars.Shown {
        MacroBars.Shown(protein: settings.showProteinRing, carbs: settings.showCarbsRing, fat: settings.showFatRing)
    }

    var showsMacros: Bool {
        dailyTarget != nil && (macrosShown.protein || macrosShown.carbs || macrosShown.fat)
    }

    // MARK: - All nutrients

    func onNutritionScopeChanged() {
        interactor.playHaptic(option: .selection)
    }

    /// One nutrient and how much of it the current scope holds.
    struct NutrientAmount: Identifiable {
        let key: NutrientKey
        let value: Double

        var id: String { key.rawValue }
        var name: String { key.name }
    }

    /// Every nutrient in scope: the plate's own, and at day scope the day's other meals' too.
    private var displayNutrients: NutrientMap {
        let plate = mealLog.totalNutrients
        guard nutritionScope == .day else { return plate }
        return otherMeals.reduce(plate) { $0 + $1.totalNutrients }
    }

    /// The nutrients of one category that the scope actually has data for.
    ///
    /// Absent nutrients are left out rather than shown as zero: a food whose source did not record
    /// its selenium is not a food containing no selenium, and printing 0 mcg would assert something
    /// the data does not support.
    func breakdown(for category: Macros) -> [NutrientAmount] {
        let nutrients = displayNutrients
        return nutrients.recordedKeys(in: category).compactMap { key in
            guard let value = nutrients[key] else { return nil }
            return NutrientAmount(key: key, value: value)
        }
    }

    /// Calories are whole; everything else keeps one decimal below 10, where a tenth of a gram is
    /// a meaningful share of the amount, and none above it.
    func formatted(_ amount: NutrientAmount) -> String {
        let unit = amount.key.unit
        if amount.key == .calories {
            return "\(Int(amount.value.rounded())) \(unit)"
        }
        let precision = amount.value < 10 ? 1 : 0
        return "\(amount.value.formatted(.number.precision(.fractionLength(precision)))) \(unit)"
    }
}

extension AddMealPresenter {
    enum Event: LoggableEvent {
        case onAppear
        case onDisappear
        case saveMealStart
        case saveMealSuccess
        case saveMealFail(error: Error)
        case saveDraftFail(error: Error)
        case deleteDraftFail(error: Error)
        case cameraFail(error: Error)

        var eventName: String {
            switch self {
            case .onAppear:         return "AddMealView_Appear"
            case .onDisappear:      return "AddMealView_Disappear"
            case .saveMealStart:    return "AddMealView_SaveMeal_Start"
            case .saveMealSuccess:  return "AddMealView_SaveMeal_Success"
            case .saveMealFail:     return "AddMealView_SaveMeal_Fail"
            case .saveDraftFail:    return "AddMealView_SaveDraft_Fail"
            case .deleteDraftFail:  return "AddMealView_DeleteDraft_Fail"
            case .cameraFail:       return "AddMealView_Camera_Fail"
            }
        }

        var parameters: [String: Any]? {
            switch self {
            case .saveMealFail(error: let error), .saveDraftFail(error: let error), .deleteDraftFail(error: let error),
                 .cameraFail(error: let error):
                return error.eventParameters
            default:
                return nil
            }
        }

        var type: LogType {
            switch self {
            case .saveMealFail, .saveDraftFail, .cameraFail:
                return .severe
            case .deleteDraftFail:
                return .warning
            default:
                return .analytic
            }
        }
    }
}

enum NutritionScope: String, DataSyncModelProtocol, CaseIterable {
    var id: String { self.rawValue }
    case plate
    case day

    var title: String {
        switch self {
        case .plate: return String(localized: "Plate")
        case .day: return String(localized: "Day")
        }
    }
}
