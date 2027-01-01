//
//  ShortFoodDay.swift
//  Compound
//
//  Whether a day of food looks short enough to ask about. `maths/src/shortFoodDay.ts` is the reference, and
//  contracts/fixtures/short-food-day-parity.json holds the two to the same answers.
//

import Foundation

enum ShortFoodDay {

    /// Every one is Compound's own choice, not a finding.
    enum Constants {
        /// Under this share of the usual, whatever was logged.
        static let farUnder = 0.6
        /// Under this share, with a lunch or a dinner missing that is there most days.
        static let under = 0.85
        /// The usual is the middle of this many full days...
        static let usualDays = 14
        /// ...out of this many days before the one asked about...
        static let windowDays = 28
        /// ...and it takes this many before there is a usual.
        static let leastDays = 7
        /// The share of those days that is "most".
        static let mostDays = 0.7
        /// The same answer this many times running, or none, and the question rests...
        static let running = 2
        /// ...for this many days.
        static let restDays = 14
    }

    /// Breakfast is skipped too often to miss, and a snack has no time of its own.
    enum MainMeal: String, CaseIterable {
        case lunch, dinner
    }

    struct PastDay {
        /// 1 is the day before the one asked about.
        let daysBefore: Int
        let kcal: Double
        /// The main meals in it, or nil where the log has no times.
        let meals: [MainMeal]?
    }

    struct Finding: Equatable {
        var asks = false
        /// What they usually log, or nil until there are enough full days.
        var usual: Double?
        /// The main meals that are there most days and weren't on this one.
        var missing: [MainMeal] = []
    }

    /// `past` holds full days only, in any order. `target` is that day's own: a low day that was planned isn't
    /// short.
    static func find(kcal: Double, target: Double?, meals: [MainMeal]?, past: [PastDay]) -> Finding {
        let recent = past
            .filter { (1...Constants.windowDays).contains($0.daysBefore) }
            .sorted { $0.daysBefore < $1.daysBefore }
            .prefix(Constants.usualDays)
        guard recent.count >= Constants.leastDays, let usual = median(recent.map(\.kcal)) else { return Finding() }
        let missing = missing(from: meals, recent: Array(recent))
        let base = min(usual, target ?? usual)
        let isShort = kcal < Constants.farUnder * base || (kcal < Constants.under * base && !missing.isEmpty)
        return Finding(asks: kcal > 0 && isShort, usual: usual, missing: missing)
    }

    private static func missing(from meals: [MainMeal]?, recent: [PastDay]) -> [MainMeal] {
        let timed = recent.compactMap(\.meals)
        guard let meals, timed.count >= Constants.leastDays else { return [] }
        return MainMeal.allCases.filter { meal in
            !meals.contains(meal)
                && Double(timed.filter { $0.contains(meal) }.count) >= Constants.mostDays * Double(timed.count)
        }
    }

    // MARK: - Resting

    enum Answer: String {
        case yes, missed
        /// It was shown, and left.
        case ignored
    }

    struct PastAnswer {
        let daysAgo: Int
        let answer: Answer
    }

    /// The last two answers were both yes, or both none, less than two weeks ago.
    static func rests(after answers: [PastAnswer]) -> Bool {
        let last = answers.sorted { $0.daysAgo < $1.daysAgo }.prefix(Constants.running)
        guard last.count == Constants.running, let latest = last.first, latest.answer != .missed else { return false }
        return last.allSatisfy { $0.answer == latest.answer } && latest.daysAgo <= Constants.restDays
    }

    // MARK: - A usual meal

    /// The middle of the last fourteen, each figure on its own. `past` is newest first.
    static func usualMeal(_ past: [DailyMacroTarget]) -> DailyMacroTarget? {
        let last = past.prefix(Constants.usualDays)
        guard let calories = median(last.map(\.calories)), let protein = median(last.map(\.proteinGrams)),
              let carbs = median(last.map(\.carbGrams)), let fat = median(last.map(\.fatGrams)) else { return nil }
        return DailyMacroTarget(calories: calories, proteinGrams: protein, carbGrams: carbs, fatGrams: fat)
    }

    static func median(_ values: [Double]) -> Double? {
        guard !values.isEmpty else { return nil }
        let sorted = values.sorted()
        let middle = sorted.count / 2
        return sorted.count.isMultiple(of: 2) ? (sorted[middle - 1] + sorted[middle]) / 2 : sorted[middle]
    }
}
