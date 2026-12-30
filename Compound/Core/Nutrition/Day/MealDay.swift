//
//  MealDay.swift
//  Compound
//
//  A day of meals, worked out for the Nutrition tab: its one big figure, what each meal's plate has room
//  for, and the meal that can be logged again in one tap. Pure functions of what was logged and a date,
//  ported from the React Native app's `nutrition/mealDay.ts`.
//

import Foundation

enum MealDay {

    // What follows is Compound's own choice, not a finding.

    /// The foods a meal's plate has room to name.
    static let rowsOnPlate = 3

    // MARK: - The figure

    enum FigureKind: Equatable {
        /// Nothing is eaten yet, so all of it is still to eat.
        case toEat
        case left
        case over
        /// There is no target, so there is only what was eaten.
        case eaten
    }

    struct Figure: Equatable {
        let kind: FigureKind
        let calories: Double

        var label: String {
            switch kind {
            case .toEat: return String(localized: "kcal to eat")
            case .left: return String(localized: "kcal left")
            case .over: return String(localized: "kcal over")
            case .eaten: return String(localized: "kcal eaten")
            }
        }
    }

    static func figure(eaten: Double, target: Double?) -> Figure {
        guard let target, target > 0 else { return Figure(kind: .eaten, calories: eaten) }
        let left = (target - eaten).rounded()
        return Figure(kind: left < 0 ? .over : eaten > 0 ? .left : .toEat, calories: abs(left))
    }

    /// Whether a target is reached, by the figures as they are shown.
    static func isMet(_ eaten: Double, target: Double) -> Bool {
        target > 0 && eaten.rounded() >= target.rounded()
    }

    // MARK: - A meal's plate

    /// The foods there is room to name, and how many more there are.
    static func foodsOnPlate(_ items: [MealItemModel]) -> (shown: [MealItemModel], more: Int) {
        guard items.count > rowsOnPlate else { return (items, 0) }
        return (Array(items.prefix(rowsOnPlate - 1)), items.count - (rowsOnPlate - 1))
    }

    /// Protein, carbs and fat as shares of a meal's energy, in that order, at Atwater's kilocalories in a
    /// gram. Empty when it has none of them.
    static func energyShares(protein: Double, carbs: Double, fat: Double) -> [Double] {
        let energy = [max(0, protein) * 4, max(0, carbs) * 4, max(0, fat) * 9]
        let total = energy.reduce(0, +)
        return total > 0 ? energy.map { $0 / total } : []
    }

    // MARK: - The same again

    struct Repeat: Equatable {
        let name: MealName
        let meal: MealLogModel
        /// When to log it.
        let time: Date
    }

    /// The next meal of the same day last week that hasn't been eaten today, to log now, or at its own time
    /// when now would make it another meal. One whose time is long gone isn't offered.
    static func mealToRepeat(_ meals: [MealLogModel], now: Date, calendar: Calendar = .current) -> Repeat? {
        guard let lastWeek = calendar.date(byAdding: .day, value: -7, to: now)?.dayKey else { return nil }
        let today = now.dayKey
        // A day's total from Apple Health is not a meal.
        let logged = meals.filter { !$0.isHealthKitImport }
        var eaten = logged.filter { $0.dayKey == today }.map { MealName(at: $0.date, calendar: calendar) }
        for meal in logged.filter({ $0.dayKey == lastWeek }).sorted(by: { $0.date < $1.date }) {
            let name = MealName(at: meal.date, calendar: calendar)
            // Each meal today stands for one of last week's, so a second snack is still offered.
            if let same = eaten.firstIndex(of: name) {
                eaten.remove(at: same)
                continue
            }
            guard !meal.items.isEmpty,
                  let planned = calendar.date(
                    bySettingHour: calendar.component(.hour, from: meal.date),
                    minute: calendar.component(.minute, from: meal.date),
                    second: 0,
                    of: now
                  ),
                  now.timeIntervalSince(planned) <= Double(TodayMoments.lateMinutes) * 60 else { continue }
            return Repeat(name: name, meal: meal, time: MealName(at: now, calendar: calendar) == name ? now : planned)
        }
        return nil
    }

    // MARK: - The day's name

    /// The day the screen is on: "Tuesday" today and through the week before, "Yesterday", then "Dec 14".
    static func title(of day: Date, now: Date, calendar: Calendar = .current, locale: Locale = .autoupdatingCurrent) -> String {
        let days = calendar.dateComponents([.day], from: calendar.startOfDay(for: day), to: calendar.startOfDay(for: now)).day ?? 0
        switch days {
        case 1:
            return String(localized: "Yesterday")
        case 0, 2..<7:
            return day.formatted(.dateTime.weekday(.wide).locale(locale)).capitalizedFirst(locale)
        default:
            return day.formatted(.dateTime.day().month(.abbreviated).locale(locale)).capitalizedFirst(locale)
        }
    }
}

private extension String {
    /// Spanish writes its weekdays small, which a title is not.
    func capitalizedFirst(_ locale: Locale) -> String {
        prefix(1).uppercased(with: locale) + dropFirst()
    }
}

extension MealLogModel {
    /// The same foods as a new meal at another time, on that time's day.
    func copied(to date: Date, authorId: String) -> MealLogModel {
        MealLogModel(authorId: authorId, dayKey: date.dayKey, date: date, items: items, notes: notes)
    }

    /// The same foods as a new meal on another day, at the time of day they were eaten.
    func copied(toDay day: Date, authorId: String, calendar: Calendar = .current) -> MealLogModel {
        let time = calendar.dateComponents([.hour, .minute], from: date)
        let date = calendar.date(bySettingHour: time.hour ?? 0, minute: time.minute ?? 0, second: 0, of: day) ?? day
        return copied(to: date, authorId: authorId)
    }
}
