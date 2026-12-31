//
//  VisitGymTests.swift
//  CompoundUnitTests
//

import Foundation
import Testing
@testable import Compound

/// A gym visited once, a machine that is out of order, and a bar with no number.
@MainActor
struct VisitGymTests {

    private final class Interactor: SpyGlobalInteractor, VisitGymInteractor {
        var userId: String? = "me"
        var currentUser: UserModel?
        var allExercises: [ExerciseModel] = PrebuiltSeedData.exercises
        var workoutSessions: [WorkoutSessionModel] = []
        private(set) var gym: GymProfileModel?
        private(set) var standIns: [StandIn] = []
        private(set) var isForgotten = false

        func startVisit(_ gym: GymProfileModel, standIns: [StandIn], isForgotten: Bool) async throws {
            self.gym = gym
            self.standIns = standIns
            self.isForgotten = isForgotten
        }
    }

    private final class Router: GlobalRouter {
        let router: AnyRouter = TestRouting.anyRouter
    }

    private static func exercise(_ id: String) throws -> ExerciseModel {
        try #require(PrebuiltSeedData.exercises.first { $0.id == "system-\(id)" })
    }

    private func template(_ ids: [String]) throws -> WorkoutTemplateModel {
        WorkoutTemplateModel(
            id: "push", authorId: "me", name: "Push",
            exercises: try ids.map { WorkoutTemplateExercise(id: "slot-\($0)", exercise: try Self.exercise($0), setRestTimers: false) }
        )
    }

    @Test("Test Only What Was Tapped Is There")
    func testKit() throws {
        let gym = GymProfileModel(authorId: "me", name: "Hotel").having([.dumbbells, .bench])
        #expect(gym.allEquipment.contains { $0.isActive && $0.ref.equipmentId == "dumbbells" })
        #expect(!gym.allEquipment.contains { $0.isActive && $0.ref.kind == .cableMachine })
        #expect(gym.canDo(try Self.exercise("dumbbell-seated-shoulder-press")))
        #expect(!gym.canDo(try Self.exercise("wide-grip-cable-lat-pulldown")))
    }

    @Test("Test What It Can't Do Is Swapped, And Tapping More Swaps Less")
    func testSwaps() async throws {
        let interactor = Interactor()
        let presenter = VisitGymPresenter(
            interactor: interactor, router: Router(),
            delegate: VisitGymDelegate(template: try template(["barbell-bench-press", "dumbbell-seated-shoulder-press"]), mesocycleId: "plan")
        )
        #expect(presenter.standIns.count + presenter.without == 1)
        presenter.onKitPressed(.barbell)
        #expect(presenter.standIns.isEmpty)
        #expect(presenter.without == 0)
        presenter.onKitPressed(.barbell)
        presenter.name = " Hotel Gym "
        await presenter.onTrainPressed()
        #expect(interactor.gym?.name == "Hotel Gym")
        #expect(interactor.isForgotten)
        #expect(interactor.standIns.allSatisfy { $0.gymId == interactor.gym?.id && $0.until != nil })
    }

    @Test("Test A Visited Gym Is Over After A Week, Unless It Is Kept")
    func testForgetting() {
        let visited = VisitedGyms(userId: "me", defaults: TestManagers.scratchDefaults("visited-gyms"))
        let now = Date()
        visited.add("hotel", now: now)
        visited.add("beach", now: now)
        visited.keep("beach")
        #expect(visited.over(now: now.addingTimeInterval(6 * 86_400)).isEmpty)
        #expect(visited.over(now: now.addingTimeInterval(8 * 86_400)) == ["hotel"])
    }

    // MARK: - Out of order

    @Test("Test Out Of Order Today Ends At Midnight, And Otherwise Is Asked About In A Week")
    func testRepair() throws {
        let now = Date(timeIntervalSince1970: 1_798_640_000)
        let today = StandIn.repair(of: "pulldown", with: "pull-up", gymId: "gym", isTodayOnly: true, now: now)
        #expect(today.until == Calendar.current.date(byAdding: .day, value: 1, to: Calendar.current.startOfDay(for: now)))
        #expect(today.asksAt == nil)
        let open = StandIn.repair(of: "pulldown", with: "pull-up", gymId: "gym", isTodayOnly: false, now: now)
        #expect(open.until == nil)
        #expect(open.isRepair)
        let asks = try #require(open.asksAt)
        #expect(asks > now.addingTimeInterval(6 * 86_400) && asks <= now.addingTimeInterval(7 * 86_400))
    }

    // MARK: - A bar with no number

    @Test("Test A Bar Is What The Scale Says With It, Less Without")
    func testWeighing() {
        #expect(BarWeighing(with: 96.2, without: 81.2).bar(step: 0.5) == 15)
        #expect(BarWeighing(with: 96.3, without: 81.2).bar(step: 0.5) == 15)
        #expect(BarWeighing(with: 0, without: 81.2).bar(step: 0.5) == nil)
        #expect(BarWeighing(with: 80, without: 81.2).bar(step: 0.5) == nil)
    }

    @Test("Test A Bar That Can't Be Weighed Counts Nothing, And Nothing Else May")
    func testUnweighed() {
        var gym = GymProfileModel(authorId: "me", name: "Gym")
        gym.putOnRack(RackDraft(kind: .bar, weight: 0, unit: .kilograms))
        #expect(gym.rack(.bar, unit: .kilograms).contains { $0.weight == 0 })
        gym.putOnRack(RackDraft(kind: .plate, weight: 0, unit: .kilograms))
        #expect(!gym.rack(.plate, unit: .kilograms).contains { $0.weight == 0 })
    }
}
