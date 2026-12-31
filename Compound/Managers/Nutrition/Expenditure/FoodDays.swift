//
//  FoodDays.swift
//  Compound
//

import Foundation

/// Which days of food say what was really eaten. The habits, the energy balance and their cards all ask
/// here, by the rule the expenditure estimate reads a day with (`ExpenditureEngine`), so that one coffee is
/// a day of food nowhere.
struct FoodDays {

    enum Day: Equatable {
        case nothing
        /// Logged, and under half of what they burn, with nobody having said that was everything.
        case half(kcal: Double)
        case full(kcal: Double)
        /// They said it was a fast, with whatever was logged.
        case fast(kcal: Double)
        /// They said it isn't all there, or it is in a break from logging.
        case leftOut

        /// What was eaten, for a day that counts.
        var countedKcal: Double? {
            switch self {
            case .full(let kcal), .fast(let kcal): return kcal
            case .nothing, .half, .leftOut: return nil
            }
        }

        var counts: Bool { countedKcal != nil }
    }

    private let intake: [Date: Double]
    private let annotations: [Date: NutritionDayAnnotation]
    private let loggingBreak: LoggingBreak?
    private let calendar: Calendar
    /// What was burned on a day.
    let expenditure: (Date) -> Double

    init(
        meals: [MealLogModel],
        annotations: [NutritionDayAnnotation] = [],
        loggingBreak: LoggingBreak? = nil,
        calendar: Calendar = .current,
        expenditure: @escaping (Date) -> Double
    ) {
        var byKey: [String: Double] = [:]
        for meal in meals { byKey[meal.dayKey, default: 0] += meal.totalCalories }
        var intake: [Date: Double] = [:]
        for (key, kcal) in byKey {
            guard let date = Date(dayKey: key) else { continue }
            intake[calendar.startOfDay(for: date), default: 0] += kcal
        }
        self.intake = intake.filter { $0.value > 0 }
        self.annotations = Dictionary(
            annotations.compactMap { annotation in
                Date(dayKey: annotation.dayKey).map { (calendar.startOfDay(for: $0), annotation) }
            },
            uniquingKeysWith: { _, later in later }
        )
        self.loggingBreak = loggingBreak
        self.calendar = calendar
        self.expenditure = expenditure
    }

    /// The first day with anything to say.
    var first: Date? {
        (Array(intake.keys) + annotations.filter { $0.value.isFastingDay }.map(\.key)).min()
    }

    var loggedDays: [Date] { intake.keys.sorted() }

    func isInBreak(_ date: Date) -> Bool {
        loggingBreak?.contains(calendar.startOfDay(for: date)) ?? false
    }

    func day(_ date: Date) -> Day {
        let day = calendar.startOfDay(for: date)
        let annotation = annotations[day]
        if annotation?.isPartiallyLogged == true || isInBreak(day) { return .leftOut }
        if annotation?.isFastingDay == true { return .fast(kcal: intake[day] ?? 0) }
        guard let kcal = intake[day] else { return .nothing }
        return kcal < ExpenditureEngine.Constants.partialDayFraction * expenditure(day) ? .half(kcal: kcal) : .full(kcal: kcal)
    }
}

extension CoreInteractor {
    var foodDays: FoodDays {
        remembered.foodDays.value(on: Date()) {
            FoodDays(
                meals: userMeals,
                annotations: nutritionDayAnnotations,
                loggingBreak: loggingBreak,
                expenditure: EnergyBalanceSummary.expenditureLookup(
                    history: expenditureHistory,
                    formulaKcal: estimateTDEE(user: currentUser),
                    calendar: .current
                )
            )
        }
    }
}
