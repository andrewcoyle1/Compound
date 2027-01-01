//
//  ProgressTab.swift
//  Compound
//
//  What the Progress tab shows for the time picked: the goal's figure at the top, and the plates under it.
//

import Foundation

struct ProgressTab {
    /// The big place at the top.
    enum Lead {
        case weight(ProgressSeries, WeightState)
        /// The goal's weight is the trend's, or past it.
        case reached(ProgressSeries, WeightGoal)
        /// They train and don't weigh in: how many lifts really went up.
        case lifts(risen: Int, compared: Int)
        /// There is nothing to compare yet.
        case nothing
    }

    enum WeightState: Equatable {
        case plain
        /// It moved, and away from the goal.
        case wrongWay
        /// The latest weigh-in ended a time with none.
        case back
        /// One weigh-in is a figure and not a change.
        case first
    }

    /// Something to begin, drawn dashed.
    enum Starter: String, CaseIterable, Identifiable {
        case weighIn, train, food, measure, photo, health
        var id: String { rawValue }
    }

    let lead: Lead
    /// How far the trend has gone from the weight being held, once it is out of the band around it.
    private(set) var driftKg: Double?
    /// Two across, with their lines.
    var big: [ProgressSeries] = []
    /// Three across.
    var small: [ProgressSeries] = []
    var starters: [Starter] = []
    /// Everything it was picked from, so that a screen that shows the rest too doesn't read the logs again.
    let weight: ProgressSeries
    let lifts: [ProgressSeries]
    /// Those from before the range too.
    let everyLift: [ProgressSeries]
    let tapes: [ProgressSeries]
    /// Expenditure, steps, body fat, eaten and protein, with or without anything in them.
    let others: [ProgressSeries]

    static let bigPlaces = 2
    static let smallPlaces = 3

    init(reader: ProgressReader, goal: WeightGoal?, isGoalReached: Bool = false, isHidden: (ProgressMetric) -> Bool = { _ in false }) {
        let weight = reader.weight
        let everyLift = reader.everyLift
        let lifts = ProgressReader.trained(everyLift)
        lead = Self.lead(weight: weight, lifts: lifts, goal: goal, isGoalReached: isGoalReached)
        if let goal, goal.isMaintaining, let trendKg = weight.points.last?.value, abs(trendKg - goal.targetWeightKg) > goal.bandKg {
            driftKg = trendKg - goal.targetWeightKg
        }

        let tapes = reader.tapes.map { reader.tape($0) }
        let others = [ProgressMetric.expenditure, .steps, .bodyFat, .eaten, .protein].map { reader.series($0) }
        self.weight = weight
        self.lifts = lifts
        self.everyLift = everyLift
        self.tapes = tapes
        self.others = others
        // The lift trained most and the waist first: the two that say what a change in weight was.
        var bigOnes: [ProgressSeries] = []
        for index in 0..<Self.bigPlaces {
            if index < lifts.count { bigOnes.append(lifts[index]) }
            if index < tapes.count { bigOnes.append(tapes[index]) }
        }
        big = Array(bigOnes.filter { !isHidden($0.metric) }.prefix(Self.bigPlaces))

        small = Array(others.filter { !isHidden($0.metric) && !$0.isEmpty }.prefix(Self.smallPlaces))
        starters = Self.starters(self, weight: weight, hasFood: !reader.meals.isEmpty, hasTape: !tapes.isEmpty)
    }

    private static func lead(
        weight: ProgressSeries,
        lifts: [ProgressSeries],
        goal: WeightGoal?,
        isGoalReached: Bool
    ) -> Lead {
        guard let latest = weight.points.last else {
            let compared = lifts.filter { $0.change != nil }
            if !compared.isEmpty {
                return .lifts(risen: compared.count { $0.verdict == .moved && ($0.change ?? 0) > 0 }, compared: compared.count)
            }
            // Weigh-ins from before the range still say where they stand.
            return weight.isEmpty ? .nothing : .weight(weight, .first)
        }
        if let goal, isGoalReached || Self.isReached(goal, trendKg: latest.value) { return .reached(weight, goal) }
        guard let change = weight.change else { return .weight(weight, .first) }
        if let gap = weight.gap, gap.upperBound == latest.date { return .weight(weight, .back) }
        if let goal, weight.verdict == .moved, (goal.isLosing && change > 0) || (goal.isGaining && change < 0) {
            return .weight(weight, .wrongWay)
        }
        return .weight(weight, .plain)
    }

    static func isReached(_ goal: WeightGoal, trendKg: Double) -> Bool {
        (goal.isLosing && trendKg <= goal.targetWeightKg) || (goal.isGaining && trendKg >= goal.targetWeightKg)
    }

    private static func starters(_ tab: ProgressTab, weight: ProgressSeries, hasFood: Bool, hasTape: Bool) -> [Starter] {
        let hasLifts = tab.big.contains { if case .lift = $0.metric { return true } else { return false } }
        if case .nothing = tab.lead, tab.big.isEmpty, tab.small.isEmpty { return Starter.allCases }
        // Beside plates there is only room to offer what would fill the grid.
        var offers: [Starter] = []
        if weight.isEmpty { offers.append(.weighIn) }
        if !hasLifts { offers.append(.train) }
        if !hasTape { offers.append(.measure) }
        if !hasFood { offers.append(.food) }
        return Array(offers.prefix(bigPlaces - tab.big.count))
    }

    /// About when the goal is reached at its own rate (`MethodInfo.goalTimeline`), or nil when there is
    /// nowhere left to go or no rate to go at.
    static func goalDate(_ goal: WeightGoal, trendKg: Double, now: Date, calendar: Calendar) -> Date? {
        guard !goal.isMaintaining, !isReached(goal, trendKg: trendKg) else { return nil }
        let weeks = GoalTimeline.weeks(distanceKg: goal.targetWeightKg - trendKg, weeklyRateKg: goal.weeklyChangeKg)
        guard weeks > 0 else { return nil }
        return calendar.date(byAdding: .day, value: 7 * weeks, to: now)
    }
}
