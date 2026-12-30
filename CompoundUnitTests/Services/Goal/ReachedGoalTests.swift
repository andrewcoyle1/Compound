//
//  ReachedGoalTests.swift
//  CompoundUnitTests
//

import Foundation
import Testing
@testable import Compound

/// What calories are worked out from once a weight goal has been reached. The goal's rate used to
/// apply for as long as the goal was active, so the app kept asking for a deficit past the target.
@MainActor
struct ReachedGoalTests {

    private static let start = Calendar.current.date(byAdding: .day, value: -60, to: Calendar.current.startOfDay(for: Date())) ?? Date()

    private func goal(from start: Double, to target: Double, status: WeightGoal.GoalStatus = .active) -> WeightGoal {
        WeightGoal(
            userId: "user-1",
            objective: target < start ? .loseWeight : target > start ? .gainWeight : .maintain,
            startingWeightKg: start,
            targetWeightKg: target,
            weeklyChangeKg: target == start ? 0 : 0.5,
            createdAt: Self.start,
            status: status
        )
    }

    /// One weigh-in a day from the day the goal was set, ten at each weight, so the trend settles on
    /// each in turn. `daysBefore` starts them that much earlier.
    private func weighIns(_ weights: [Double], daysBefore: Int = 0) -> [BodyMeasurementEntry] {
        weights.flatMap { Array(repeating: $0, count: 10) }.enumerated().map { day, weight in
            BodyMeasurementEntry(
                id: "w\(day)",
                authorId: "author-1",
                weightKg: weight,
                date: Self.start.addingTimeInterval(Double(day - daysBefore) * 86_400 + 43_200)
            )
        }
    }

    @Test("Test A Goal Is Reached When The Trend Gets To Its Target")
    func testReached() {
        #expect(!goal(from: 80, to: 78).isReached(weighIns: weighIns([80, 79])))
        #expect(goal(from: 80, to: 78).isReached(weighIns: weighIns([80, 79, 77.5])))
        #expect(!goal(from: 70, to: 72).isReached(weighIns: weighIns([70, 71])))
        #expect(goal(from: 70, to: 72).isReached(weighIns: weighIns([70, 71, 72.5])))
    }

    @Test("Test One Low Weigh-In Does Not Reach It")
    func testOneLowWeighIn() {
        var entries = weighIns([80, 79])
        entries[entries.count - 1].weightKg = 77.9
        #expect(!goal(from: 80, to: 78).isReached(weighIns: entries))
    }

    @Test("Test It Stays Reached Within The Band, And Not Beyond It")
    func testTheBand() {
        #expect(goal(from: 80, to: 78).isReached(weighIns: weighIns([80, 79, 77.5, 78.4])))
        #expect(!goal(from: 80, to: 78).isReached(weighIns: weighIns([80, 79, 77.5, 78.4, 79.5])))
        // Close to the target without ever having got there is not there.
        #expect(!goal(from: 80, to: 78).isReached(weighIns: weighIns([80, 79, 78.4])))
    }

    @Test("Test Weigh-Ins From Before The Goal Do Not Reach It")
    func testWeighInsFromBeforeTheGoal() {
        #expect(!goal(from: 78.5, to: 78).isReached(weighIns: weighIns([77.5, 78.5], daysBefore: 12)))
    }

    @Test("Test Maintaining Has Nothing To Reach")
    func testMaintaining() {
        #expect(!goal(from: 78, to: 78).isReached(weighIns: weighIns([78])))
        #expect(!goal(from: 80, to: 78).isReached(weighIns: []))
    }

    // MARK: - The calories

    private func interactor(goal: WeightGoal, weights: [Double]) async throws -> CoreInteractor {
        let container = DevPreview().container()
        container.register(GoalManager.self, service: try await TestManagers.signedInGoalManager(goal: goal))
        container.register(
            BodyMeasurementsManager.self,
            service: await TestManagers.signedInBodyMeasurementsManager(entries: weighIns(weights))
        )
        return CoreInteractor(container: container)
    }

    private func dailyTarget(_ core: CoreInteractor) -> Double {
        let delegate = DietPlanDelegate(
            preferredDiet: .balanced, calorieFloor: .standard, calorieDistribution: .even, proteinIntake: .moderate, isFromSettings: true
        )
        let plan = core.computeDietPlan(user: UserModel(userId: "user-1"), delegate: delegate, expenditureKcal: 2_600)
        return plan.days.map(\.calories).reduce(0, +) / Double(plan.days.count)
    }

    @Test("Test A Plan Rebuilt After Reaching The Goal Keeps The Weight There")
    func testPlanAfterReachingTheGoal() async throws {
        let onTheWay = try await interactor(goal: goal(from: 80, to: 78), weights: [80, 79])
        #expect(!onTheWay.isCurrentGoalReached)
        #expect(abs(dailyTarget(onTheWay) - 2_050) < 1)

        let lost = try await interactor(goal: goal(from: 80, to: 78), weights: [80, 79, 77.5])
        #expect(lost.isCurrentGoalReached)
        #expect(abs(dailyTarget(lost) - 2_600) < 1)
        #expect(lost.currentGoal?.objective == .loseWeight)

        let gained = try await interactor(goal: goal(from: 70, to: 72), weights: [70, 71, 72.5])
        #expect(abs(dailyTarget(gained) - 2_600) < 1)
    }

    /// The weekly suggestion moves back towards expenditure, by its usual step.
    @Test("Test The Suggested Target Stops Taking The Weight Past The Goal")
    func testTheSuggestion() throws {
        let today = Date()
        let estimate = ExpenditureEstimate(
            day: today, kcal: 2_600, source: .adaptive, isProvisional: false, trendWeightKg: 77.5, weeklyTrendChangeKg: -0.5,
            loggedDays: 24, weighInCount: 20, windowDays: 28, stepAdjustmentKcal: 0, sdKcal: 100
        )
        let plan = DietPlan(
            planId: "plan-1", userId: "user-1", createdAt: Self.start, tdeeEstimate: 2_600,
            preferredDiet: PreferredDiet.balanced.rawValue, calorieFloor: CalorieFloor.standard.rawValue, trainingType: "moderate",
            calorieDistribution: CalorieDistribution.even.rawValue, proteinIntake: ProteinIntake.moderate.rawValue,
            days: Array(repeating: DailyMacroTarget(calories: 2_050, proteinGrams: 150, carbGrams: 200, fatGrams: 70), count: 7)
        )
        let settings = NutritionStrategySettings(authorId: "user-1")
        func suggestion(_ weights: [Double]) -> TargetProposal? {
            TargetProposal.make(
                estimate: estimate, plan: plan, goal: goal(from: 80, to: 78).forCalories(weighIns: weighIns(weights)), settings: settings
            )
        }

        #expect(suggestion([80, 79]) == nil)
        #expect(suggestion([80, 79, 77.5])?.proposedTargetKcal == 2_200)
    }
}
