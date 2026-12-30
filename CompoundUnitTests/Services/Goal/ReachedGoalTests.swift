//
//  ReachedGoalTests.swift
//  CompoundUnitTests
//

import Foundation
import Testing
@testable import Compound

/// When a weight goal counts as reached, and that its rate asks for nothing more once it is. The app used to
/// go on asking for a deficit past the target.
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

    @Test("Test Reaching The Goal Changes No Plan By Itself")
    func testReachingChangesNothing() async throws {
        let onTheWay = try await interactor(goal: goal(from: 80, to: 78), weights: [80, 79])
        #expect(!onTheWay.isCurrentGoalReached)

        let lost = try await interactor(goal: goal(from: 80, to: 78), weights: [80, 79, 77.5])
        #expect(lost.isCurrentGoalReached)
        #expect(lost.currentGoal?.objective == .loseWeight)
        // The goal's rate is past use, and nothing takes its place until something is picked.
        #expect(lost.targetProposal == nil)
        #expect(lost.adherenceNote == nil)
    }

    @Test("Test The Day It Was Reached Is The First The Trend Was There")
    func testReachedOn() throws {
        let entries = weighIns([80, 79, 77.5, 78.4])
        let day = try #require(goal(from: 80, to: 78).reachedOn(weighIns: entries))
        #expect(day > entries[19].date)
        #expect(day <= entries[29].date)
        #expect(goal(from: 80, to: 78).reachedOn(weighIns: weighIns([80, 79])) == nil)
    }

    @Test("Test The Band Is A Hundredth Of The Weight, And Never Under 0.7 kg")
    func testBandWidth() {
        #expect(abs(goal(from: 90, to: 81).bandKg - 0.81) < 0.001)
        #expect(abs(goal(from: 60, to: 55).bandKg - 0.7) < 0.001)
    }

    @Test("Test A Goal That Was Reached Is Put Away As Completed")
    func testEndsAsCompleted() async throws {
        let old = goal(from: 80, to: 78)
        let manager = try await TestManagers.signedInGoalManager(goal: old)
        let next = WeightGoal(
            userId: "user-1", objective: .maintain, startingWeightKg: 78, targetWeightKg: 78, weeklyChangeKg: 0, createdAt: Date(), id: "next-goal"
        )
        try await manager.saveGoal(next, endingLastAs: .completed)
        #expect(await TestManagers.eventually { manager.currentGoal?.id == next.id })
    }

    // MARK: - The screen

    private final class Router: YourPlanRouter {
        let router: AnyRouter = TestRouting.anyRouter
        func showYourPlanPart(_ part: YourPlanPart, presenter: YourPlanPresenter) { }
        func showLogWeightView() { }
        func showAlert(title: String, error: Error) { }
    }

    @Test("Test The Screen Offers Holding First, At The Weight Reached")
    func testTheScreen() async throws {
        let core = try await interactor(goal: goal(from: 80, to: 78), weights: [80, 79, 77.5])
        let presenter = GoalReachedPresenter(interactor: core, router: Router())
        #expect(presenter.goal?.targetWeightKg == 78)
        #expect(presenter.reachedOn != nil)
        #expect(presenter.choices.first == .maintain)
        #expect(presenter.picked == .maintain)
        #expect(presenter.plan.draft.targetKg == 78)
        #expect(presenter.band == 77.22...78.78)
        // Nothing is saved by looking.
        #expect(core.currentGoal?.objective == .loseWeight)

        presenter.onChoicePressed(.gainWeight)
        #expect(presenter.plan.draft.objective == .gainWeight)
        #expect(presenter.plan.draft.targetKg > 78)
        presenter.onChoicePressed(.maintain)
        #expect(presenter.plan.draft.targetKg == 78)
    }

    @Test("Test Without A Goal There Is Nothing To Pick Up")
    func testNoGoal() async throws {
        let holding = try await interactor(goal: goal(from: 78, to: 78), weights: [78])
        #expect(GoalReachedPresenter(interactor: holding, router: Router()).goal == nil)
    }
}
