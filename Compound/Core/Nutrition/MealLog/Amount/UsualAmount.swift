//
//  UsualAmount.swift
//  Compound
//

import Foundation

/// The amount a food is logged at most often, for the dot over its ruler.
struct UsualAmount: Equatable {
    let item: MealItemModel
    let times: Int

    /// Once is only the last time.
    var isHabit: Bool { times > 1 }
}

extension Tray {
    /// Over the weeks before a day, leaving out the meal it is asked for. Those logged as often: the newest.
    static func usualAmount(
        of key: String,
        in meals: [MealLogModel],
        before day: Date,
        except mealId: String? = nil,
        calendar: Calendar = .current
    ) -> UsualAmount? {
        guard let earliest = calendar.date(byAdding: .day, value: -usualDays, to: day) else { return nil }
        var found: [UsualAmount] = []
        let recent = meals.filter { $0.mealId != mealId && $0.date >= earliest && $0.date <= day }.sorted { $0.date > $1.date }
        for item in recent.flatMap(\.items) where item.foodKey == key && item.amount > 0 {
            let same = found.firstIndex { $0.item.unit == item.unit && abs($0.item.amount - item.amount) < 0.005 }
            if let same {
                found[same] = UsualAmount(item: found[same].item, times: found[same].times + 1)
            } else {
                found.append(UsualAmount(item: item, times: 1))
            }
        }
        // The first of those logged as often is the newest.
        return found.reduce(nil) { best, usual in usual.times > (best?.times ?? 0) ? usual : best }
    }
}
