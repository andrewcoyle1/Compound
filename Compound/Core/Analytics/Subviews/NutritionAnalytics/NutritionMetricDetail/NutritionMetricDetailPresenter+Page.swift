//
//  NutritionMetricDetailPresenter+Page.swift
//  Compound
//

import Foundation

extension NutritionMetricDetailPresenter {

    struct Page {
        let figures: DailyFigures
        /// Protein, carbs and fat a day, over the same days. Only for calories.
        let macros: DailyMacroTarget?
        /// The mean against the plan's over the days that count.
        let fromTarget: Double?
        let note: ProgressMetricPresenter.Note
    }

    /// Calories and macros are one page: the calories lead, and the macros are under them.
    var isCalories: Bool { metric == .calories || metric == .macros }

    var title: String { isCalories ? NutritionMetric.calories.title : metric.title }

    var unit: String { metric.yAxisSuffix.trimmingCharacters(in: .whitespaces) }

    /// Read once for each drawing of the screen: it goes through every day.
    var page: Page {
        let calendar = Calendar.current
        let food = interactor.foodDays
        let figures = DailyFigures(range: range, now: Date(), calendar: calendar) { reading($0, food: food) }
        return Page(
            figures: figures,
            macros: isCalories ? macros(over: figures.countedDays) : nil,
            fromTarget: fromTarget(figures),
            note: note(figures)
        )
    }

    private func reading(_ date: Date, food: FoodDays) -> DailyFigures.Reading {
        let day = food.day(date)
        if isCalories {
            if let kcal = day.countedKcal { return .counted(kcal) }
        } else if metric.usesTotals {
            if day.counts { return .counted(amounts[date] ?? 0) }
        } else if day.counts, let amount = amounts[date] {
            // A day whose foods carry no figure for it says nothing about it, so it isn't a zero.
            return .counted(amount)
        }
        return amounts[date].map(DailyFigures.Reading.leftOut) ?? .missing
    }

    private func macros(over days: [Date]) -> DailyMacroTarget? {
        guard !days.isEmpty else { return nil }
        let count = Double(days.count)
        let logged = days.compactMap { totals[$0] }
        return DailyMacroTarget(
            calories: logged.map(\.calories).reduce(0, +) / count,
            proteinGrams: logged.map(\.proteinGrams).reduce(0, +) / count,
            carbGrams: logged.map(\.carbGrams).reduce(0, +) / count,
            fatGrams: logged.map(\.fatGrams).reduce(0, +) / count
        )
    }

    /// The plan is the one followed now, so a whole year isn't held against it.
    private func fromTarget(_ figures: DailyFigures) -> Double? {
        guard range != .year, let average = figures.average else { return nil }
        let planned = figures.countedDays.compactMap { targets[Calendar.current.component(.weekday, from: $0)] }
        guard planned.count == figures.countedDays.count, !planned.isEmpty else { return nil }
        return average - planned.reduce(0, +) / Double(planned.count)
    }

    private func note(_ figures: DailyFigures) -> ProgressMetricPresenter.Note {
        let missing = figures.missingDays.count
        let half = figures.leftOutDays.count
        if missing == 0 && half == 0 {
            return .init(title: String(localized: "Every day logged"), detail: String(localized: "Today joins in once it's over."))
        }
        if range == .week, missing + half == 1, let day = (figures.missingDays + figures.leftOutDays).first {
            let name = day.formatted(.dateTime.weekday(.wide))
            return .init(
                title: missing == 1
                    ? String(localized: "\(name) had nothing logged")
                    : String(localized: "\(name) isn't all there"),
                detail: String(localized: "It's left out of the average, and never counted as zero.")
            )
        }
        var details: [String] = []
        if missing > 0 { details.append(String(localized: "\(missing) days have nothing logged. They're left out, and never counted as zero.")) }
        if half > 0 { details.append(String(localized: "\(half) days aren't all there, so they're left out too.")) }
        return .init(title: String(localized: "The mean of \(figures.countedDays.count) days"), detail: details.joined(separator: " "))
    }

    /// "142", "2.4"
    func text(_ amount: Double) -> String {
        amount.formatted(.number.precision(.fractionLength(isCalories || amount >= 10 ? 0 : 1)))
    }

    func signed(_ amount: Double) -> String {
        guard text(abs(amount)) != text(0) else { return 0.formatted() }
        return amount.formatted(
            .number.precision(.fractionLength(isCalories || abs(amount) >= 10 ? 0 : 1)).sign(strategy: .always(includingZero: false))
        )
    }
}
