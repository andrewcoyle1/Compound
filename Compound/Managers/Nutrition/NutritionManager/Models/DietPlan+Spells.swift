//
//  DietPlan+Spells.swift
//  Compound
//
//  Days with targets of their own that end by themselves: a break from losing, and a week with one bigger
//  day. The plan under them stays as it is.
//

import Foundation

extension DietPlan {

    struct Spell: Codable, Equatable, Sendable {
        /// What it is, as `SpellKind` writes it. Kept as words, so that one a newer build writes survives.
        let kind: String
        /// The first and last day, as day keys.
        let startsOn: String
        let endsOn: String
        /// Monday first, like the plan's own.
        let days: [DailyMacroTarget]

        var isBreak: Bool { kind == SpellKind.rest.rawValue }

        func contains(_ dayKey: String) -> Bool { startsOn <= dayKey && dayKey <= endsOn }
    }

    enum SpellKind: String {
        case rest = "break"
        case biggerDay = "bigger_day"
    }

    /// About a year of them.
    static let mostSpells = 26

    /// The one a day is in.
    func spell(on dayKey: String) -> Spell? {
        spells?.last { $0.contains(dayKey) && $0.days.count == 7 }
    }

    /// The one under way on a day, or the next to come.
    func spell(from dayKey: String) -> Spell? {
        spells?.filter { $0.endsOn >= dayKey && $0.days.count == 7 }.min { $0.startsOn < $1.startsOn }
    }

    /// With one more, in place of any that wasn't over when it begins.
    func adding(_ spell: Spell) -> DietPlan {
        var plan = endingSpells(before: spell.startsOn)
        plan.spells = Array(((plan.spells ?? []) + [spell]).suffix(Self.mostSpells))
        return plan
    }

    /// Nothing special from a day on. Days gone by keep what they had.
    func endingSpells(before dayKey: String, calendar: Calendar = .current) -> DietPlan {
        guard let spells else { return self }
        let dayBefore = Date(dayKey: dayKey).flatMap { calendar.date(byAdding: .day, value: -1, to: $0) }?.dayKey ?? dayKey
        let kept = spells.filter { $0.startsOn < dayKey }.map { spell in
            spell.endsOn < dayKey ? spell : Spell(kind: spell.kind, startsOn: spell.startsOn, endsOn: dayBefore, days: spell.days)
        }
        var plan = self
        plan.spells = kept.isEmpty ? nil : kept
        return plan
    }

    // MARK: - Making one

    /// Every day at what you burn, for some weeks.
    func restSpell(burnKcal: Double, from start: Date, weeks: Int, calendar: Calendar = .current) -> Spell? {
        guard let average = days.average?.calories, days.count == 7, weeks > 0,
              let end = calendar.date(byAdding: .day, value: weeks * 7 - 1, to: start) else { return nil }
        let more = burnKcal - average
        return Spell(
            kind: SpellKind.rest.rawValue,
            startsOn: start.dayKey,
            endsOn: end.dayKey,
            days: days.map { $0.moved(to: $0.calories + more) }
        )
    }

    /// Seven days that add up to the same, with one of them bigger. The rest give it back in equal parts,
    /// and none goes under `floorKcal`: one that would is held there, and the others give the more.
    func biggerDaySpell(on date: Date, kcal: Double, from start: Date, floorKcal: Double, calendar: Calendar = .current) -> Spell? {
        guard days.count == 7, let end = calendar.date(byAdding: .day, value: 6, to: start) else { return nil }
        let big = Self.weekdayIndex(of: date, calendar: calendar)
        var week = days.map(\.calories)
        var owed = kcal - week[big]
        week[big] = kcal
        var giving = week.indices.filter { $0 != big && week[$0] > floorKcal }
        while owed > 0.5, !giving.isEmpty {
            let share = owed / Double(giving.count)
            for index in giving {
                let given = min(share, week[index] - floorKcal)
                week[index] -= given
                owed -= given
            }
            giving = giving.filter { week[$0] > floorKcal + 0.01 }
        }
        guard owed <= 0.5 else { return nil }
        return Spell(
            kind: SpellKind.biggerDay.rawValue,
            startsOn: start.dayKey,
            endsOn: end.dayKey,
            days: zip(days, week).map { $0.moved(to: $1) }
        )
    }

    /// The most one day can have while the others stay at the floor or over it.
    func biggestDayKcal(on date: Date, floorKcal: Double, calendar: Calendar = .current) -> Double {
        guard days.count == 7 else { return 0 }
        let big = Self.weekdayIndex(of: date, calendar: calendar)
        let room = days.indices.filter { $0 != big }.reduce(0) { $0 + max(0, days[$1].calories - floorKcal) }
        return days[big].calories + room
    }
}

extension DailyMacroTarget {
    /// Another number of calories. Protein stays, and carbs and fat share the change as they share the day.
    func moved(to kcal: Double) -> DailyMacroTarget {
        let rest = carbGrams * 4 + fatGrams * 9
        guard rest > 0 else { return DailyMacroTarget(calories: kcal, proteinGrams: proteinGrams, carbGrams: carbGrams, fatGrams: fatGrams) }
        let scale = max(0, (rest + kcal - calories) / rest)
        return DailyMacroTarget(calories: kcal, proteinGrams: proteinGrams, carbGrams: carbGrams * scale, fatGrams: fatGrams * scale)
    }

    /// The grams somebody set for themselves, and the calories they add up to.
    init(ownProtein protein: Double, carbs: Double, fat: Double) {
        self.init(calories: protein * 4 + carbs * 4 + fat * 9, proteinGrams: protein, carbGrams: carbs, fatGrams: fat)
    }
}
