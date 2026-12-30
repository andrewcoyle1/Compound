//
//  DayLeft.swift
//  Compound
//
//  What a meal or a food leaves of its day. Pure functions of what was logged and the plan.
//

import Foundation

struct DayLeft: Equatable {
    /// What the figures are of.
    enum Moment: Equatable {
        /// A meal of today's that is logged.
        case today
        /// Something about to be logged.
        case afterThis
        /// A meal of another day.
        case day(Date)
    }

    struct Amounts: Equatable {
        var calories: Double = 0
        var protein: Double = 0

        init(calories: Double = 0, protein: Double = 0) {
            self.calories = calories
            self.protein = protein
        }

        init(_ meals: [MealLogModel]) {
            calories = meals.reduce(0) { $0 + $1.totalCalories }
            protein = meals.reduce(0) { $0 + $1.totalProteinGrams }
        }
    }

    let moment: Moment
    /// The day without it.
    let before: Amounts
    let adding: Amounts
    /// `nil` without a plan, when there is only what was eaten.
    let target: Amounts?

    init(moment: Moment, before: Amounts, adding: Amounts, target: DailyMacroTarget?) {
        self.moment = moment
        self.before = before
        self.adding = adding
        self.target = target.flatMap { $0.calories > 0 ? Amounts(calories: $0.calories, protein: $0.proteinGrams) : nil }
    }

    /// After something about to be logged. What else is on its plate counts too, though it isn't logged yet:
    /// it is eaten with it. The same food there is left out, because this takes its place.
    static func after(
        _ item: MealItemModel,
        plate: [MealItemModel],
        on date: Date,
        meals: [MealLogModel],
        plan: DietPlan?,
        calendar: Calendar = .current
    ) -> DayLeft {
        var before = Amounts(meals)
        for other in plate where other.foodKey != item.foodKey {
            before.calories += other.calories ?? 0
            before.protein += other.proteinGrams ?? 0
        }
        return DayLeft(
            moment: calendar.isDateInToday(date) ? .afterThis : .day(date),
            before: before,
            adding: Amounts(calories: item.calories ?? 0, protein: item.proteinGrams ?? 0),
            target: plan?.target(on: date, calendar: calendar)
        )
    }

    // MARK: - In words

    /// A figure and what it is: "1,133" "kcal".
    struct Part: Equatable {
        let figure: String
        let words: String
    }

    private var eaten: Amounts {
        Amounts(calories: before.calories + adding.calories, protein: before.protein + adding.protein)
    }

    private var isOver: Bool { target.map { $0.calories.rounded() < eaten.calories.rounded() } ?? false }

    func title(locale: Locale = .autoupdatingCurrent) -> String {
        if case .day(let date) = moment {
            return String(localized: "That \(date.formatted(.dateTime.weekday(.wide).locale(locale)))")
        }
        guard target != nil else {
            return moment == .today ? String(localized: "Eaten today") : String(localized: "Eaten after this")
        }
        switch (moment, isOver) {
        case (.afterThis, false): return String(localized: "Left after this")
        case (.afterThis, true): return String(localized: "Over after this")
        case (_, false): return String(localized: "Left today")
        case (_, true): return String(localized: "Over today")
        }
    }

    /// Today says over or left once, in its title. Another day has the date there, so its figures say it.
    var energy: Part {
        guard let target else { return Part(figure: Self.whole(eaten.calories), words: "kcal") }
        let figure = Self.whole(abs(target.calories.rounded() - eaten.calories.rounded()))
        guard case .day = moment else { return Part(figure: figure, words: "kcal") }
        return Part(figure: figure, words: isOver ? String(localized: "kcal over") : String(localized: "kcal left"))
    }

    var protein: Part? {
        guard let target else { return Part(figure: Self.whole(eaten.protein), words: String(localized: "g protein")) }
        guard target.protein > 0 else { return nil }
        let left = target.protein.rounded() - eaten.protein.rounded()
        if left <= 0 { return Part(figure: Self.whole(eaten.protein), words: String(localized: "g protein, met")) }
        // Under a title that says over, a bare figure would read as too much protein.
        guard case .day = moment else {
            return Part(figure: Self.whole(left), words: isOver ? String(localized: "g protein to go") : String(localized: "g protein"))
        }
        return Part(figure: Self.whole(left), words: String(localized: "g protein short"))
    }

    private static func whole(_ value: Double) -> String {
        value.formatted(.number.precision(.fractionLength(0)))
    }

    // MARK: - The bar

    /// What was eaten before and what this adds, as shares of the target, or of all of it when that is more.
    var shares: (before: Double, adding: Double)? {
        guard let target else { return nil }
        let whole = max(target.calories, eaten.calories)
        guard whole > 0 else { return nil }
        return (max(0, before.calories) / whole, max(0, adding.calories) / whole)
    }

    // MARK: - Protein

    /// How far past the amount as it stands the one that meets the protein is still worth pointing at.
    /// Compound's own choice, not a finding.
    static let farthestTimes = 3.0

    /// The amount of a food that meets the day's protein, when it isn't met and the food can sensibly do it.
    func amountMeetingProtein(amount: Double) -> Double? {
        guard let target, target.protein > 0, amount > 0, adding.protein > 0 else { return nil }
        let short = target.protein - before.protein
        guard short > 0 else { return nil }
        let needed = short / (adding.protein / amount)
        return needed <= amount * Self.farthestTimes ? needed : nil
    }
}

extension DietPlan {
    /// The plan's day for a date. A plan's week starts on Monday, and a day without calories has no target.
    func target(on date: Date, calendar: Calendar = .current) -> DailyMacroTarget? {
        let index = (calendar.component(.weekday, from: date) + 5) % 7
        guard days.indices.contains(index), days[index].calories > 0 else { return nil }
        return days[index]
    }
}
