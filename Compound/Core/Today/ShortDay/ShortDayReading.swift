//
//  ShortDayReading.swift
//  Compound
//

import Foundation

/// A day of food that looks short, and what is probably missing from it.
struct ShortDayReading: Equatable {

    /// A lunch or a dinner as they usually eat it.
    struct UsualMeal: Equatable {
        let meal: ShortFoodDay.MainMeal
        let figures: DailyMacroTarget
        /// How many it is the middle of.
        let count: Int
        /// When on the short day it would have been.
        let date: Date
        /// What is in it most often, for its picture.
        let foodNames: [String]
    }

    /// Marks a meal added from here, so that a guess is never counted toward the next one.
    static let addedSourceId = "usual_meal"

    let day: Date
    let kcal: Double
    let missing: [ShortFoodDay.MainMeal]
    /// Nil unless exactly one meal is missing: with two gone, a guess at one still leaves the day short.
    let usualMeal: UsualMeal?

    var dayKey: String { day.dayKey }

    /// Nil when the day doesn't look short, or somebody has already said something about it.
    static func make(
        day: Date, meals: [MealLogModel], foodDays: FoodDays, target: Double?, calendar: Calendar = .current
    ) -> ShortDayReading? {
        let kcal: Double
        switch foodDays.day(day) {
        case .half(let logged), .full(let logged): kcal = logged
        case .nothing, .fast, .leftOut: return nil
        }
        let days = (0...ShortFoodDay.Constants.windowDays).compactMap { calendar.date(byAdding: .day, value: -$0, to: day) }
        let keys = Set(days.map(\.dayKey))
        let byDay = Dictionary(grouping: meals.filter { keys.contains($0.dayKey) }, by: \.dayKey)

        let past = days.enumerated().dropFirst().compactMap { offset, date -> ShortFoodDay.PastDay? in
            guard case .full(let kcal) = foodDays.day(date) else { return nil }
            return ShortFoodDay.PastDay(daysBefore: offset, kcal: kcal, meals: mainMeals(in: byDay[date.dayKey] ?? [], calendar: calendar))
        }
        let finding = ShortFoodDay.find(
            kcal: kcal, target: target, meals: mainMeals(in: byDay[day.dayKey] ?? [], calendar: calendar), past: past
        )
        guard finding.asks else { return nil }
        let earlier = days.dropFirst().map { byDay[$0.dayKey] ?? [] }
        let usual = finding.missing.count == 1 ? finding.missing.first : nil
        return ShortDayReading(
            day: day, kcal: kcal, missing: finding.missing,
            usualMeal: usual.flatMap { usualMeal($0, on: day, earlier: earlier, calendar: calendar) }
        )
    }

    /// Nil where Apple Health filled the day in: its totals come without times.
    private static func mainMeals(in meals: [MealLogModel], calendar: Calendar) -> [ShortFoodDay.MainMeal]? {
        guard !meals.contains(where: \.isHealthKitImport) else { return nil }
        return ShortFoodDay.MainMeal.allCases.filter { main in
            meals.contains { $0.totalCalories > 0 && main.holds($0.date, calendar: calendar) }
        }
    }

    /// `earlier` is each day's meals, newest first.
    private static func usualMeal(
        _ main: ShortFoodDay.MainMeal, on day: Date, earlier: [[MealLogModel]], calendar: Calendar
    ) -> UsualMeal? {
        let times = earlier
            .map { meals in
                meals.filter { meal in
                    !meal.isHealthKitImport && meal.totalCalories > 0 && main.holds(meal.date, calendar: calendar)
                        && !meal.items.contains { $0.sourceId == addedSourceId }
                }
            }
            .filter { !$0.isEmpty }
            .prefix(ShortFoodDay.Constants.usualDays)
        let minutes = times.compactMap(\.first).map { meal in
            Double(calendar.component(.hour, from: meal.date) * 60 + calendar.component(.minute, from: meal.date))
        }
        guard let figures = ShortFoodDay.usualMeal(times.map(MealLogManager.totals(of:))),
              let minute = ShortFoodDay.median(minutes).map(Int.init),
              let date = calendar.date(bySettingHour: minute / 60, minute: minute % 60, second: 0, of: day) else { return nil }
        return UsualMeal(
            meal: main, figures: figures, count: times.count, date: date,
            foodNames: times.flatMap { $0.flatMap(\.items).map(\.displayName) }
        )
    }
}

extension ShortFoodDay.MainMeal {
    /// By the hours Today names its meals with.
    func holds(_ date: Date, calendar: Calendar = .current) -> Bool {
        let name = MealName(at: date, calendar: calendar)
        switch self {
        case .lunch: return name == .lunch
        case .dinner: return name == .dinner
        }
    }
}

extension ShortDayReading {
    /// "1,700 kcal, no dinner"
    var detail: String {
        let logged = Format.kcal(kcal)
        switch missing {
        case [.lunch]: return String(localized: "Yesterday: \(logged), no lunch")
        case [.dinner]: return String(localized: "Yesterday: \(logged), no dinner")
        case []: return String(localized: "Yesterday: \(logged)")
        default: return String(localized: "Yesterday: \(logged), no lunch or dinner")
        }
    }

    /// The three foods that are in it most often, on a plate.
    var picture: RecipePicture {
        var counts: [FoodPicture: Int] = [:]
        var order: [FoodPicture] = []
        for name in usualMeal?.foodNames ?? [] {
            guard let food = FoodPicture(named: name), food != .plate else { continue }
            if counts[food] == nil { order.append(food) }
            counts[food, default: 0] += 1
        }
        // Sorting keeps no order among equals, so the one eaten last goes first by hand.
        let ranked = order.enumerated().sorted {
            (counts[$0.element] ?? 0, -$0.offset) > (counts[$1.element] ?? 0, -$1.offset)
        }
        return .plate(ranked.prefix(RecipePicture.mostOnAPlate).map(\.element))
    }
}

extension ShortDayReading.UsualMeal {
    /// "Your usual dinner"
    var title: String {
        switch meal {
        case .lunch: return String(localized: "Your usual lunch")
        case .dinner: return String(localized: "Your usual dinner")
        }
    }

    /// One line on the day, with the figures and no food behind them.
    func logged(authorId: String, dayKey: String) -> MealLogModel {
        let name = meal == .lunch ? String(localized: "Usual Lunch") : String(localized: "Usual Dinner")
        let item = MealItemModel(
            itemId: UUID().uuidString, sourceType: .quickAdd, sourceId: ShortDayReading.addedSourceId, displayName: name,
            amount: 1, unit: "serving",
            nutrients: NutrientMap([
                .calories: figures.calories, .protein: figures.proteinGrams, .carbs: figures.carbGrams, .fatTotal: figures.fatGrams
            ])
        )
        return MealLogModel(authorId: authorId, dayKey: dayKey, date: date, items: [item])
    }
}
