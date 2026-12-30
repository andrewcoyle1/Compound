//
//  LogAgain.swift
//  Compound
//
//  When a meal is had again, and how much of it. Pure functions.
//

import Foundation

struct LogAgain: Equatable {
    enum Time: Hashable, CaseIterable {
        case now
        case evening
        case tomorrow
    }

    enum Portion: Hashable, CaseIterable {
        case same
        case half

        var share: Double { self == .same ? 1 : 0.5 }
    }

    var time: Time = .now
    var portion: Portion = .same

    /// The hour a meal put aside for the evening is logged at. Compound's own choice.
    static let eveningHour = 19

    /// This evening is offered only while it is still to come.
    static func times(now: Date, calendar: Calendar = .current) -> [Time] {
        calendar.component(.hour, from: now) < eveningHour - 1 ? Time.allCases : [.now, .tomorrow]
    }

    /// Tomorrow it is at the time it was eaten.
    func date(of meal: MealLogModel, now: Date, calendar: Calendar = .current) -> Date {
        switch time {
        case .now:
            return now
        case .evening:
            return calendar.date(bySettingHour: Self.eveningHour, minute: 0, second: 0, of: now) ?? now
        case .tomorrow:
            let tomorrow = calendar.date(byAdding: .day, value: 1, to: now) ?? now
            let eaten = calendar.dateComponents([.hour, .minute], from: meal.date)
            return calendar.date(bySettingHour: eaten.hour ?? 12, minute: eaten.minute ?? 0, second: 0, of: tomorrow) ?? tomorrow
        }
    }

    func meal(from meal: MealLogModel, authorId: String, now: Date, calendar: Calendar = .current) -> MealLogModel {
        let date = date(of: meal, now: now, calendar: calendar)
        let items = meal.items.map { $0.with(amount: $0.amount * portion.share).asNewItem() }
        return MealLogModel(authorId: authorId, dayKey: date.dayKey, date: date, items: items)
    }
}

/// How much of a logged meal was eaten: one share for all of it, less the foods that were finished.
struct AtePart: Equatable {
    static let shares: [Double] = [0.25, 1 / 3, 0.5, 2 / 3, 0.75]

    var share = 0.5
    var finished: Set<String> = []

    func item(_ item: MealItemModel) -> MealItemModel {
        finished.contains(item.itemId) ? item : item.with(amount: rounded(item.amount * share, unit: item.unit))
    }

    /// A third of 100 g is 33.3 g, as near as a scale gets. Pieces keep their thirds.
    private func rounded(_ amount: Double, unit: String) -> Double {
        unit == "g" || unit == "ml" ? NutritionScaling.rounded(amount) : amount
    }
}
