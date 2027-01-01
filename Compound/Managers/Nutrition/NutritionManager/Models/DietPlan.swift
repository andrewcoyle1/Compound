//
//  DietPlan.swift
//  Compound
//
//  Created by Andrew Coyle on 13/10/2025.
//

import Foundation

/// Every declared field is written or cleared on a save (`ReplacesClearedFields`), so that going back to
/// the same calories every day takes the bigger days away.
struct DietPlan: DataSyncModelProtocol, Equatable, ReplacesClearedFields {
    
    var id: String {
        self.planId
    }
    
    let planId: String
    let userId: String?
    let createdAt: Date
    let tdeeEstimate: Double
    // Selections used
    let preferredDiet: String
    let calorieFloor: String
    let trainingType: String
    let calorieDistribution: String
    let proteinIntake: String
    // 7 entries, one per day
    let days: [DailyMacroTarget]
    /// The weekdays picked for more calories, Monday = 0. Nil spreads them evenly.
    var highDays: [Int]?
    /// The day `days` begins, as a day key. Nil for a plan saved before targets had a beginning: it has
    /// always been so.
    var startsOn: String?
    /// The targets before this one, oldest first, so that a day gone by keeps the one it had.
    var earlier: [EarlierTarget]?
    /// Days that are different and end by themselves, oldest first (`DietPlan+Spells`).
    var spells: [Spell]?
    /// The numbers are the person's own: nothing but them changes them.
    var isOwn: Bool?

    /// A week of targets that a later one has replaced. It holds until the next one's `startsOn`.
    struct EarlierTarget: Codable, Equatable, Sendable {
        let startsOn: String?
        let days: [DailyMacroTarget]
    }

    /// The property names themselves: this model was stored before it had keys of its own.
    enum CodingKeys: String, CodingKey, CaseIterable {
        case planId, userId, createdAt, tdeeEstimate
        case preferredDiet, calorieFloor, trainingType, calorieDistribution, proteinIntake
        case days, highDays, startsOn, earlier, spells, isOwn
    }

    static let mock: DietPlan = DietPlan(
        planId: "mock-plan-123",
        userId: "mock-user-456",
        createdAt: Date(),
        tdeeEstimate: 2500,
        preferredDiet: "Balanced",
        calorieFloor: "1800",
        trainingType: "Strength",
        calorieDistribution: "40/30/30",
        proteinIntake: "High",
        days: DailyMacroTarget.mocks
    )
}

// MARK: - Which target a day has

extension DietPlan {

    /// About a year of weekly changes.
    static let mostEarlier = 52

    /// The week of targets, Monday first, in force on a day.
    func days(on dayKey: String) -> [DailyMacroTarget] {
        if let spell = spell(on: dayKey) { return spell.days }
        guard let startsOn, dayKey < startsOn, let earlier, !earlier.isEmpty else { return days }
        return (earlier.last { $0.startsOn.map { $0 <= dayKey } ?? true } ?? earlier[0]).days
    }

    /// Whether there were targets before a day. Changing them makes a new plan, which remembers the ones it replaced.
    func hasRun(before day: Date) -> Bool {
        if createdAt < day { return true }
        let key = day.dayKey
        return startsOn.map { $0 < key } ?? false || (earlier ?? []).contains { $0.startsOn.map { $0 < key } ?? true }
    }

    /// The day's target, or nil when the plan has none for its weekday.
    func day(on date: Date, calendar: Calendar = .current) -> DailyMacroTarget? {
        let week = days(on: date.dayKey)
        let index = Self.weekdayIndex(of: date, calendar: calendar)
        return week.indices.contains(index) ? week[index] : nil
    }

    /// Monday = 0.
    static func weekdayIndex(of date: Date, calendar: Calendar = .current) -> Int {
        (calendar.component(.weekday, from: date) + 5) % 7
    }

    /// The seven targets of the week a day is in, each as it was on its own day. The week begins where the
    /// calendar says, and the targets come Monday first whichever day that is. Empty for a plan that
    /// doesn't hold a whole week.
    func week(of date: Date, calendar: Calendar = .current) -> [DailyMacroTarget] {
        guard let start = calendar.dateInterval(of: .weekOfYear, for: date)?.start else { return [] }
        let dates = (0..<7).compactMap { calendar.date(byAdding: .day, value: $0, to: start) }
        let week = dates
            .sorted { Self.weekdayIndex(of: $0, calendar: calendar) < Self.weekdayIndex(of: $1, calendar: calendar) }
            .compactMap { day(on: $0, calendar: calendar) }
        return week.count == 7 ? week : []
    }

    /// This plan, taking over from another on a day and remembering what came before.
    ///
    /// One that was still to come is dropped, since no day ever had it.
    func replacing(_ old: DietPlan?, from dayKey: String) -> DietPlan {
        var plan = self
        // A new target ends a break, and the days it had stay.
        plan.spells = old?.endingSpells(before: dayKey).spells
        guard let old, !old.days.isEmpty else {
            plan.startsOn = dayKey
            plan.earlier = nil
            return plan
        }
        // The same targets on every day: what changed is only what they were worked out from.
        if old.days == days, old.startsOn.map({ $0 <= dayKey }) ?? true {
            plan.startsOn = old.startsOn
            plan.earlier = old.earlier
            plan.spells = old.spells
            return plan
        }
        let before = (old.earlier ?? []) + [EarlierTarget(startsOn: old.startsOn, days: old.days)]
        let kept = before.filter { $0.startsOn.map { $0 < dayKey } ?? true }
        plan.startsOn = dayKey
        plan.earlier = kept.isEmpty ? nil : Array(kept.suffix(Self.mostEarlier))
        return plan
    }
}
