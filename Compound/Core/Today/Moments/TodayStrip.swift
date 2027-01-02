//
//  TodayStrip.swift
//  Compound
//
//  How the day's moments fit along the top of Today. Up to six have a circle each. With more, what is finished
//  is stacked, and never what is still to do.
//

import Foundation

struct TodayStrip: Equatable {

    /// Finished moments that share a circle until it is tapped.
    struct Stack: Equatable {
        let moments: [TodayMoment]
    }

    /// As many circles as stay clear of one another on an iPhone. Compound's own choice, not a finding.
    static let most = 6

    /// Every moment with a place, in order, the stacked ones too.
    let moments: [TodayMoment]
    let stacks: [Stack]

    /// `shownId` is on the stage, so it always keeps its place.
    init(_ all: [TodayMoment], shownId: String? = nil) {
        var units = all.map { [$0] }
        if units.count > Self.most { units = Self.withMealsTogether(units) }
        if units.count > Self.most { units = Self.withEarliestTogether(units) }
        if units.count > Self.most { units = Self.withoutLaterMeals(units, shownId: shownId) }
        moments = units.flatMap(\.self)
        stacks = units.filter { $0.count > 1 }.map(Stack.init)
    }

    /// Finished meals with nothing between them become one.
    private static func withMealsTogether(_ units: [[TodayMoment]]) -> [[TodayMoment]] {
        units.reduce(into: []) { result, unit in
            if let last = result.last?.last, last.isMeal, unit.allSatisfy(\.isMeal) {
                result[result.count - 1] += unit
            } else {
                result.append(unit)
            }
        }
    }

    /// The day's first finished things become one: just enough of them to fit, and any stack that would be next to it.
    private static func withEarliestTogether(_ units: [[TodayMoment]]) -> [[TodayMoment]] {
        // Steps last all day, so they stay at the end even when their goal is reached.
        let finished = units.prefix { $0.allSatisfy { $0.isDone && $0.kind != .steps } }.count
        var folded = min(finished, units.count - most + 1)
        guard folded > 0 else { return units }
        while folded < finished, units[folded].count > 1 { folded += 1 }
        return [units.prefix(folded).flatMap(\.self)] + units.dropFirst(folded)
    }

    /// Nothing finished is left to stack, so the later meals wait until the one before them is logged.
    private static func withoutLaterMeals(_ units: [[TodayMoment]], shownId: String?) -> [[TodayMoment]] {
        var units = units
        while units.count > most {
            let expected = units.indices.filter { index in
                if case .nextMeal = units[index][0].kind { true } else { false }
            }
            guard let last = expected.dropFirst().last(where: { units[$0][0].id != shownId }) else { break }
            units.remove(at: last)
        }
        return units
    }
}

private extension TodayMoment {
    /// A logged one.
    var isMeal: Bool {
        if case .meal = kind { true } else { false }
    }
}

// MARK: - On the ribbon

extension TodayStrip.Stack {

    private var isMeals: Bool { moments.allSatisfy(\.isMeal) }

    /// "2 meals", or "4 done" when there is more than food in it.
    var name: String {
        isMeals ? String(localized: "\(moments.count) meals") : String(localized: "\(moments.count) done")
    }

    /// Its name, then the times of its meals or what its moments are.
    var spoken: String {
        let each = moments.map { moment in
            guard isMeals, let time = moment.time else { return moment.name }
            return time.formatted(date: .omitted, time: .shortened)
        }
        return "\(name), \(each.formatted(.list(type: .and)))"
    }

    var ribbonStack: RibbonStack {
        RibbonStack(stopIds: moments.map(\.id), symbol: isMeals ? Symbol.meal : Symbol.selected, caption: name, spoken: spoken)
    }
}
