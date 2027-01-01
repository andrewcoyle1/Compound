//
//  TodayPresenter+Meal.swift
//  Compound
//
//  What a logged meal shows on the stage.
//

import Foundation

extension TodayPresenter {

    func mealStage(_ meal: MealLogModel) -> MealStage.Content {
        MealStage.Content(
            title: MealName(at: meal.date).title,
            calories: meal.totalCalories.formatted(.number.precision(.fractionLength(0))),
            picture: RecipePicture(meal: meal),
            protein: Self.grams(meal.items.map(\.proteinGrams)),
            carbs: Self.grams(meal.items.map(\.carbGrams)),
            fat: Self.grams(meal.items.map(\.fatGrams)),
            foods: Self.mainFoods(of: meal.items),
            remark: nightRemark(meal) ?? leftRemark(meal)
        )
    }

    func onSeeMealPressed(_ meal: MealLogModel) {
        router.showMealDetailView(delegate: MealDetailDelegate(meal: meal))
    }

    /// A dash when none of the foods says.
    private static func grams(_ values: [Double?]) -> String {
        let known = values.compactMap(\.self)
        return known.isEmpty ? Format.placeholder : Format.grams(known.reduce(0, +))
    }

    // MARK: - Its foods

    private static let foodsNamed = 3

    /// All of up to three foods. Of more, the three with the most calories: "Mostly" only when they are at least
    /// half of the meal. Nil when no food has a name.
    static func mainFoods(of items: [MealItemModel]) -> String? {
        var calories: [String: Double] = [:]
        var names: [String] = []
        for item in items {
            guard let name = shortName(item.displayName) else { continue }
            if calories[name] == nil { names.append(name) }
            calories[name, default: 0] += item.calories ?? 0
        }
        guard !names.isEmpty else { return nil }
        let byCalories = names.enumerated()
            .sorted { (-(calories[$0.element] ?? 0), $0.offset) < (-(calories[$1.element] ?? 0), $1.offset) }
            .map(\.element)
        let main = Array(byCalories.prefix(foodsNamed))
        guard names.count > foodsNamed else { return "\(main.formatted(.list(type: .and)))." }
        let total = calories.values.reduce(0, +)
        if total > 0, main.reduce(0, { $0 + (calories[$1] ?? 0) }) * 2 >= total {
            return String(localized: "Mostly \(main.formatted(.list(type: .and))).")
        }
        let others = String(localized: "\(names.count - foodsNamed) more foods")
        return "\((main + [others]).formatted(.list(type: .and)))."
    }

    /// "Milk, whole, 3.5% (organic)" is milk.
    private static func shortName(_ name: String) -> String? {
        let trim = { (text: String) in text.trimmingCharacters(in: .whitespacesAndNewlines) }
        let first = name.split { ",(".contains($0) }.map { trim(String($0)) }.first { !$0.isEmpty }
        return first ?? (trim(name).isEmpty ? nil : trim(name))
    }

    // MARK: - What it left

    /// The day starts at midnight, which someone who eats after it may not expect.
    private static let nightUntilHour = 4

    private func nightRemark(_ meal: MealLogModel) -> String? {
        guard Calendar.current.component(.hour, from: meal.date) < Self.nightUntilHour else { return nil }
        let time = meal.date.formatted(date: .omitted, time: .shortened)
        return String(localized: "At \(time), so it counts toward \(meal.date.formatted(.dateTime.weekday(.wide))).")
    }

    /// What was still to eat once this meal was logged. Nil without a target.
    private func leftRemark(_ meal: MealLogModel) -> String? {
        guard let target = nutritionTarget, target.calories > 0, let totals = nutritionTotals else { return nil }
        // The day's totals from Apple Health carry no time of a meal, so they count from the start.
        let later = interactor.userMeals.filter { $0.dayKey == meal.dayKey && $0.date > meal.date && !$0.isHealthKitImport }
        let calories = (target.calories - totals.calories + later.reduce(0) { $0 + $1.totalCalories }).rounded()
        let protein = (target.proteinGrams - totals.proteinGrams + later.reduce(0) { $0 + $1.totalProteinGrams }).rounded()
        let isLatest = later.isEmpty
        if calories < 0 {
            return String(localized: "\(Format.kcal(-calories)) over today's target.")
        }
        let left = Format.kcal(calories)
        guard target.proteinGrams > 0 else {
            return isLatest ? String(localized: "Leaves \(left).") : String(localized: "That left \(left).")
        }
        guard protein > 0 else {
            return isLatest ? String(localized: "Leaves \(left). Protein is done.") : String(localized: "That left \(left). Protein was done.")
        }
        let grams = Format.grams(protein)
        return isLatest ? String(localized: "Leaves \(left) and \(grams) of protein.") : String(localized: "That left \(left) and \(grams) of protein.")
    }
}
