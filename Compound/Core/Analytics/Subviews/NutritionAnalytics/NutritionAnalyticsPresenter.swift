import SwiftUI

@Observable
@MainActor
class NutritionAnalyticsPresenter {
    
    private let interactor: NutritionAnalyticsInteractor
    private let router: NutritionAnalyticsRouter
    private let calendar = Calendar.current
    
    var selectedDate: Date = Date()
    private(set) var dailyTotals: DailyMacroTarget?
    private(set) var dailyTarget: DailyMacroTarget?
    private(set) var dailyBreakdown: DailyNutritionBreakdown?
    private(set) var macrosLast7Days: [DailyMacroTarget] = []
    
    init(interactor: NutritionAnalyticsInteractor, router: NutritionAnalyticsRouter) {
        self.interactor = interactor
        self.router = router
    }
    
    func onViewAppear() {
        interactor.trackScreenEvent(event: Event.onAppear)
    }
    
    func onViewDisappear() {
        interactor.trackEvent(event: Event.onDisappear)
    }

    func onDismissPressed() {
        router.dismissScreen()
    }

    var dayKey: String {
        selectedDate.dayKey
    }
    
    func loadData() async {
        // Load today's totals
        do {
            dailyTotals = try interactor.getDailyTotals(dayKey: dayKey)
        } catch {
            interactor.trackEvent(event: Event.loadDailyTotalsFail(error: error))
            dailyTotals = nil
        }
        
        // Load today's target (if user has diet plan)
        if let userId = interactor.userId {
            do {
                dailyTarget = try await interactor.getDailyTarget(for: selectedDate, userId: userId)
            } catch {
                interactor.trackEvent(event: Event.loadDailyTargetFail(error: error))
                dailyTarget = nil
            }
        } else {
            dailyTarget = nil
        }
        
        // Load last 7 days for macros chart
        loadMacrosLast7Days()
        
        // Load detailed nutrition breakdown (from meal items + ingredient templates)
        do {
            dailyBreakdown = try interactor.getDailyNutritionBreakdown(dayKey: dayKey)
        } catch {
            interactor.trackEvent(event: Event.loadBreakdownFail(error: error))
            dailyBreakdown = nil
        }
    }
    
    private func loadMacrosLast7Days() {
        let startOfSelected = calendar.startOfDay(for: selectedDate)
        guard let startDate = calendar.date(byAdding: .day, value: -6, to: startOfSelected) else { return }
        
        var totals: [DailyMacroTarget] = []
        totals.reserveCapacity(7)
        for offset in 0..<7 {
            let date = calendar.date(byAdding: .day, value: offset, to: startDate) ?? startDate
            let key = date.dayKey
            do {
                let dayTotals = try interactor.getDailyTotals(dayKey: key)
                totals.append(dayTotals)
            } catch {
                interactor.trackEvent(event: Event.loadMacrosFail(error: error))
                totals.append(DailyMacroTarget(calories: 0, proteinGrams: 0, carbGrams: 0, fatGrams: 0))
            }
        }
        macrosLast7Days = totals
    }
    
    // MARK: - Chart values (current, target, max for MacroProgressChart)
    
    var caloriesCurrent: Double { dailyTotals?.calories ?? 0 }
    var caloriesTarget: Double? { dailyTarget?.calories }
    var caloriesMax: Double {
        let target = dailyTarget?.calories ?? 2000
        return max(caloriesCurrent, target * 1.2)
    }
    
    var proteinCurrent: Double { dailyTotals?.proteinGrams ?? 0 }
    var proteinTarget: Double? { dailyTarget?.proteinGrams }
    var proteinMax: Double {
        let target = dailyTarget?.proteinGrams ?? 150
        return max(proteinCurrent, target * 1.2)
    }
    
    var fatCurrent: Double { dailyTotals?.fatGrams ?? 0 }
    var fatTarget: Double? { dailyTarget?.fatGrams }
    var fatMax: Double {
        let target = dailyTarget?.fatGrams ?? 80
        return max(fatCurrent, target * 1.2)
    }
    
    var carbsCurrent: Double { dailyTotals?.carbGrams ?? 0 }
    var carbsTarget: Double? { dailyTarget?.carbGrams }
    var carbsMax: Double {
        let target = dailyTarget?.carbGrams ?? 250
        return max(carbsCurrent, target * 1.2)
    }
    
    /// The last seven days that were logged in full, today not among them until it is over.
    private var countedCalories: [Double] {
        let shownDay = calendar.startOfDay(for: selectedDate)
        let today = calendar.startOfDay(for: Date())
        let food = interactor.foodDays
        return (0..<macrosLast7Days.count).compactMap { ago in
            guard let day = calendar.date(byAdding: .day, value: -ago, to: shownDay), day < today else { return nil }
            return food.day(day).countedKcal
        }
    }

    /// Mean calories over those days (the Macros card's value). An unlogged day is not a day of eating nothing.
    var macrosAverageCalories: Double {
        let counted = countedCalories
        return counted.isEmpty ? 0 : counted.reduce(0, +) / Double(counted.count)
    }

    /// Whether the Macros card has an average to show, and over how many days it was taken.
    var macrosSubtitle: String {
        let days = countedCalories.count
        return days == 0 ? String(localized: "No Data") : EnergyBalanceSummary.loggedDaysSubtitle(days: days)
    }

    var macrosAverageText: String {
        let average = macrosAverageCalories
        return average > 0 ? average.formatted(.number.precision(.fractionLength(0))) : Format.placeholder
    }
    
    // MARK: - Breakdown helpers (for cards without targets)
    
    func formatBreakdown(_ value: Double?, unit: String) -> String {
        // `isFinite` as well as `> 0`: this runs from the view body and an amount of 100 or more
        // is printed through `Int(_:)`, which traps on an infinity. A NaN was already caught, but
        // only by accident — `.nan > 0` is false, as every comparison against NaN is. Nothing can
        // log a non-finite nutrient any more, but meals written before that was true can still be
        // read back, and the breakdown reads whatever the document holds.
        guard let value, value.isFinite, value > 0 else { return Format.placeholder }
        if value >= 100 || value == floor(value) {
            return Int(value).formatted()
        }
        return value.formatted(.number.precision(.fractionLength(1)))
    }
    
    // MARK: - What the screen lists

    struct Macro {
        let metric: NutritionMetric
        let value: Double
        let target: Double?
        let maxValue: Double
    }

    var macros: [Macro] {
        [
            Macro(metric: .calories, value: caloriesCurrent, target: caloriesTarget, maxValue: caloriesMax),
            Macro(metric: .protein, value: proteinCurrent, target: proteinTarget, maxValue: proteinMax),
            Macro(metric: .carbs, value: carbsCurrent, target: carbsTarget, maxValue: carbsMax),
            Macro(metric: .fat, value: fatCurrent, target: fatTarget, maxValue: fatMax)
        ]
    }

    struct Nutrient {
        let metric: NutritionMetric
        let value: Double?
    }

    struct NutrientGroup: Identifiable {
        let title: String
        let nutrients: [Nutrient]
        var id: String { title }
    }

    /// Only the nutrients a food can carry. Those without a field, such as omega-3, have nothing to show.
    var nutrientGroups: [NutrientGroup] {
        let day = dailyBreakdown
        return [
            NutrientGroup(title: String(localized: "Carbs"), nutrients: [
                Nutrient(metric: .fiber, value: day?.fiberGrams),
                Nutrient(metric: .netCarbs, value: day?.netCarbsGrams),
                Nutrient(metric: .sugars, value: day?.sugarGrams)
            ]),
            NutrientGroup(title: String(localized: "Fat"), nutrients: [
                Nutrient(metric: .fatMono, value: day?.fatMonounsaturatedGrams),
                Nutrient(metric: .fatPoly, value: day?.fatPolyunsaturatedGrams),
                Nutrient(metric: .fatSaturated, value: day?.fatSaturatedGrams)
            ]),
            NutrientGroup(title: String(localized: "Vitamins"), nutrients: vitamins(day)),
            NutrientGroup(title: String(localized: "Minerals"), nutrients: minerals(day)),
            NutrientGroup(title: String(localized: "Other"), nutrients: [
                Nutrient(metric: .caffeine, value: day?.caffeineMg),
                Nutrient(metric: .cholesterol, value: day?.cholesterolMg)
            ])
        ]
    }

    private func vitamins(_ day: DailyNutritionBreakdown?) -> [Nutrient] {
        [
            Nutrient(metric: .thiamin, value: day?.thiaminMg),
            Nutrient(metric: .riboflavin, value: day?.riboflavinMg),
            Nutrient(metric: .niacin, value: day?.niacinMg),
            Nutrient(metric: .pantothenicAcid, value: day?.pantothenicAcidMg),
            Nutrient(metric: .vitaminB6, value: day?.vitaminB6Mg),
            Nutrient(metric: .vitaminB12, value: day?.vitaminB12Mcg),
            Nutrient(metric: .folate, value: day?.folateMcg),
            Nutrient(metric: .vitaminA, value: day?.vitaminAMcg),
            Nutrient(metric: .vitaminC, value: day?.vitaminCMg),
            Nutrient(metric: .vitaminD, value: day?.vitaminDMcg),
            Nutrient(metric: .vitaminE, value: day?.vitaminEMg),
            Nutrient(metric: .vitaminK, value: day?.vitaminKMcg)
        ]
    }

    private func minerals(_ day: DailyNutritionBreakdown?) -> [Nutrient] {
        [
            Nutrient(metric: .calcium, value: day?.calciumMg),
            Nutrient(metric: .copper, value: day?.copperMg),
            Nutrient(metric: .iron, value: day?.ironMg),
            Nutrient(metric: .magnesium, value: day?.magnesiumMg),
            Nutrient(metric: .manganese, value: day?.manganeseMg),
            Nutrient(metric: .phosphorus, value: day?.phosphorusMg),
            Nutrient(metric: .potassium, value: day?.potassiumMg),
            Nutrient(metric: .selenium, value: day?.seleniumMcg),
            Nutrient(metric: .sodium, value: day?.sodiumMg),
            Nutrient(metric: .zinc, value: day?.zincMg)
        ]
    }

    // MARK: - Navigation

    func onMacrosPressed(themeColor: Color?) {
        router.showNutritionMetricDetailView(metric: .macros, delegate: NutritionMetricDetailDelegate(), themeColor: themeColor)
    }

    func onCaloriesPressed(themeColor: Color?) {
        router.showNutritionMetricDetailView(metric: .calories, delegate: NutritionMetricDetailDelegate(), themeColor: themeColor)
    }

    func onProteinPressed(themeColor: Color?) {
        router.showNutritionMetricDetailView(metric: .protein, delegate: NutritionMetricDetailDelegate(), themeColor: themeColor)
    }

    func onFatPressed(themeColor: Color?) {
        router.showNutritionMetricDetailView(metric: .fat, delegate: NutritionMetricDetailDelegate(), themeColor: themeColor)
    }

    func onCarbsPressed(themeColor: Color?) {
        router.showNutritionMetricDetailView(metric: .carbs, delegate: NutritionMetricDetailDelegate(), themeColor: themeColor)
    }

    func onBreakdownMetricPressed(_ metric: NutritionMetric, themeColor: Color?) {
        router.showNutritionMetricDetailView(metric: metric, delegate: NutritionMetricDetailDelegate(), themeColor: themeColor)
    }
}

extension NutritionAnalyticsPresenter {
    enum Event: LoggableEvent {
        case onAppear
        case onDisappear
        case loadDailyTotalsFail(error: Error)
        case loadDailyTargetFail(error: Error)
        case loadBreakdownFail(error: Error)
        case loadMacrosFail(error: Error)

        var eventName: String {
            switch self {
            case .onAppear:    return "NutritionAnalyticsView_Appear"
            case .onDisappear: return "NutritionAnalyticsView_Disappear"
            case .loadDailyTotalsFail: return "NutritionAnalyticsView_LoadDailyTotals_Fail"
            case .loadDailyTargetFail: return "NutritionAnalyticsView_LoadDailyTarget_Fail"
            case .loadBreakdownFail: return "NutritionAnalyticsView_LoadBreakdown_Fail"
            case .loadMacrosFail: return "NutritionAnalyticsView_LoadMacros_Fail"
            }
        }
        
        var parameters: [String: Any]? {
            switch self {
            case .loadDailyTotalsFail(let error), .loadDailyTargetFail(let error), .loadBreakdownFail(let error), .loadMacrosFail(let error):
                return error.eventParameters
            default:
                return nil
            }
        }
        
        var type: LogType {
            switch self {
            case .loadDailyTotalsFail, .loadDailyTargetFail, .loadBreakdownFail, .loadMacrosFail:
                return .warning
            default:
                return .analytic
            }
        }
    }
}
