//
//  GoalPartTests.swift
//  CompoundUnitTests
//

import Foundation
import Testing
@testable import Compound

/// The parts of the way to a goal weight, and how Today tells them: once each, up or down, and never to someone going
/// faster than they picked.
@MainActor
struct GoalPartTests {

    private static let start = Calendar.current.date(byAdding: .day, value: -60, to: Calendar.current.startOfDay(for: Date())) ?? Date()

    private func goal(from start: Double, to target: Double, weekly: Double = 0.5, status: WeightGoal.GoalStatus = .active) -> WeightGoal {
        WeightGoal(
            userId: "me", objective: target < start ? .loseWeight : target > start ? .gainWeight : .maintain,
            startingWeightKg: start, targetWeightKg: target, weeklyChangeKg: target == start ? 0 : weekly, createdAt: Self.start, status: status
        )
    }

    /// Ten days at each weight, so that the trend settles on it.
    private func weighIns(_ weights: [Double]) -> [BodyMeasurementEntry] {
        weights.flatMap { Array(repeating: $0, count: 10) }.enumerated().map { day, weight in
            BodyMeasurementEntry(
                id: "w\(day)", authorId: "me", weightKg: weight, date: Self.start.addingTimeInterval(Double(day) * 86_400 + 43_200)
            )
        }
    }

    private func part(_ goal: WeightGoal, _ weights: [Double], after days: Double = 60) -> GoalPart? {
        goal.part(weighIns: weighIns(weights), now: Self.start.addingTimeInterval(days * 86_400))
    }

    @Test("The Furthest Part The Trend Is At, Up Or Down")
    func parts() {
        #expect(part(goal(from: 80, to: 76), [80, 79.5]) == nil)
        #expect(part(goal(from: 80, to: 76), [80, 78.8]) == .quarter)
        #expect(part(goal(from: 80, to: 76), [80, 79, 77.8]) == .half)
        #expect(part(goal(from: 80, to: 76), [80, 79, 76.8]) == .threeQuarters)
        #expect(part(goal(from: 70, to: 74), [70, 71, 72.2]) == .half)
    }

    @Test("None For A Short Way, A Weight To Hold, A Goal Reached Or One That Is Over")
    func none() {
        #expect(part(goal(from: 80, to: 78.5), [80, 79.2]) == nil)
        #expect(part(goal(from: 80, to: 80), [80, 79]) == nil)
        #expect(part(goal(from: 80, to: 76), [80, 78, 75.8]) == nil)
        #expect(part(goal(from: 80, to: 76, status: .abandoned), [80, 77.8]) == nil)
    }

    @Test("Nothing For Going Faster Than The Pace That Was Picked")
    func fast() {
        // Two kilograms in three weeks at half a kilogram a week.
        #expect(part(goal(from: 80, to: 76), [80, 77.8], after: 20) == nil)
        #expect(part(goal(from: 80, to: 76, weekly: 1), [80, 77.8], after: 20) == .half)
    }

    private func makeScreen() -> (presenter: TodayPresenter, interactor: TodayPresenterTests.Interactor) {
        let interactor = TodayPresenterTests.Interactor()
        let presenter = TodayPresenter(
            interactor: interactor, router: TodayPresenterTests.Router(), defaults: TestManagers.scratchDefaults("goal-part")
        )
        return (presenter, interactor)
    }

    @Test("Today Tells A Part Once, Keeps It That Day, And Never Says It Went Back")
    func today() async {
        let (presenter, interactor) = makeScreen()
        interactor.currentGoal = goal(from: 80, to: 76)
        interactor.bodyMeasurements = weighIns([80, 79, 77.8])
        #expect(presenter.goalPart == .half)

        await presenter.onGoalPartShown(.half, after: .zero)
        await presenter.onGoalPartShown(.half, after: .zero)
        #expect(interactor.celebrated == [.goalPart])

        interactor.bodyMeasurements = weighIns([80, 79, 78.8])
        #expect(presenter.goalPart == .half)
        presenter.onGoalPartClosed(.half)
        #expect(presenter.goalPart == nil)

        interactor.bodyMeasurements = weighIns([80, 79, 76.8])
        #expect(presenter.goalPart == .threeQuarters)
    }

    @Test("Nothing Where Weight Is Hidden Or Off")
    func hidden() {
        let (presenter, interactor) = makeScreen()
        interactor.currentGoal = goal(from: 80, to: 76)
        interactor.bodyMeasurements = weighIns([80, 79, 77.8])
        interactor.analyticsSettings.isWeightHidden = true
        #expect(presenter.goalPart == nil)
        interactor.analyticsSettings.isWeightHidden = false
        presenter.isTrainingOnly = true
        #expect(presenter.goalPart == nil)
    }

    @Test("Protein Reached Plays Once A Day, And Calories Never")
    func protein() async {
        let (presenter, interactor) = makeScreen()
        interactor.target = DailyMacroTarget(calories: 2_000, proteinGrams: 150, carbGrams: 200, fatGrams: 60)
        interactor.totals = DailyMacroTarget(calories: 2_000, proteinGrams: 100, carbGrams: 200, fatGrams: 60)
        #expect(!presenter.reachedTargets.contains(.protein))
        await presenter.celebrateTargets(after: .zero)
        #expect(interactor.celebrated.isEmpty)

        interactor.totals = DailyMacroTarget(calories: 900, proteinGrams: 151, carbGrams: 20, fatGrams: 20)
        await presenter.celebrateTargets(after: .zero)
        await presenter.celebrateTargets(after: .zero)
        #expect(interactor.celebrated == [.targetReached])
        #expect(presenter.newTargets == [.protein])
    }
}
