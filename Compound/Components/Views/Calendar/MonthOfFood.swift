//
//  MonthOfFood.swift
//  Compound
//

import Foundation

/// What a month of food came to: the average of its full days, and how many of its days those were.
/// A day counts by `FoodDays`' rule, and today not until it is over.
struct MonthOfFood: Equatable {
    /// Nil until one full day is behind.
    let averageKcal: Double?
    let logged: Int
    /// The days of the month that are over.
    let over: Int

    init(days: [Date], food: FoodDays, today: Date) {
        let past = days.filter { $0 < today }
        let counted = past.compactMap { food.day($0).countedKcal }
        averageKcal = counted.isEmpty ? nil : counted.reduce(0, +) / Double(counted.count)
        logged = counted.count
        over = past.count
    }
}
