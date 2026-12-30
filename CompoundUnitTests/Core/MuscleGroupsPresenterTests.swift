//
//  MuscleGroupsPresenterTests.swift
//  CompoundUnitTests
//

import Testing
import Foundation
import SwiftUI
@testable import Compound

/// The Muscles screens: how many hard sets each muscle got, and how they are laid out.
@MainActor
struct MuscleGroupsPresenterTests {

    private final class Interactor: SpyGlobalInteractor, MuscleGroupsInteractor {
        var workoutSessions: [WorkoutSessionModel] = []
        var allExercises: [ExerciseModel] = []
        var currentUser: UserModel?
    }

    private final class Router: MuscleGroupsRouter {
        let router: AnyRouter = TestRouting.anyRouter
        private(set) var shown: [String] = []

        func showCoach(context: CoachContext) { shown.append("coach") }
        func showMuscleView(delegate: MuscleDelegate) { shown.append("muscle-\(delegate.muscle.rawValue)") }
        func showMuscleGroupDetailView(muscle: Muscles, delegate: MuscleGroupDetailDelegate, themeColor: Color?) {
            shown.append("days-\(muscle.rawValue)")
        }
        func showMuscleBalanceView() { shown.append("balance") }
        func showWorkoutsView(delegate: WorkoutsDelegate) { shown.append("workouts") }
        func showDevSettingsView() { }
    }

    private let interactor = Interactor()
    private let router = Router()

    init() {
        interactor.allExercises = [
            AnalyticsExerciseFixture.exercise(id: "bench", muscles: [.chest: .primary, .triceps: .secondary]),
            AnalyticsExerciseFixture.exercise(id: "row", muscles: [.upperBack: .primary])
        ]
    }

    /// `sets` finished sets of one exercise.
    private func session(_ templateId: String, sets: Int, daysAgo: Int, isFinished: Bool = true) -> WorkoutSessionModel {
        let one = ProgressLogs.session(daysAgo, Array(repeating: ProgressLogs.Lift(templateId, 80, 5), count: sets), isFinished: isFinished)
        return one
    }

    private func makeMuscles() -> MuscleGroupsPresenter {
        let presenter = MuscleGroupsPresenter(interactor: interactor, router: router)
        presenter.onViewAppear()
        return presenter
    }

    private func makeMuscle(_ muscle: Muscles) -> MusclePresenter {
        let presenter = MusclePresenter(interactor: interactor, router: router, delegate: MuscleDelegate(muscle: muscle))
        presenter.onViewAppear()
        return presenter
    }

    // MARK: - Every muscle

    /// A muscle worked as a secondary counts half a set.
    @Test("Test The Most Trained Comes First, And Assisting Counts Half")
    func testOrder() {
        interactor.workoutSessions = [session("bench", sets: 4, daysAgo: 1), session("row", sets: 3, daysAgo: 2)]
        let presenter = makeMuscles()
        #expect(presenter.trained.map(\.muscle) == [.chest, .upperBack, .triceps])
        #expect(presenter.trained.map(\.sets) == [4, 3, 2])
        #expect(presenter.underBandCount == 3)
    }

    @Test("Test A Workout Under Way Or Long Ago Isn't This Week's")
    func testOnlyThisWeek() {
        interactor.workoutSessions = [session("bench", sets: 4, daysAgo: 0, isFinished: false), session("row", sets: 3, daysAgo: 9)]
        #expect(makeMuscles().trained.isEmpty)
    }

    @Test("Test Every Muscle Is Either Trained Or Named As Resting")
    func testResting() throws {
        interactor.workoutSessions = [session("bench", sets: 4, daysAgo: 1)]
        let presenter = makeMuscles()
        #expect(presenter.loads.count == Muscles.allCases.count)
        let names = try #require(presenter.restingNames)
        #expect(names.contains(Muscles.neck.name))
        #expect(!names.contains(Muscles.chest.name))
    }

    @Test("Test Every Button Goes Somewhere")
    func testRoutes() {
        let presenter = makeMuscles()
        presenter.onMusclePressed(.lats)
        presenter.onMuscleBalancePressed()
        presenter.onStartWorkoutPressed()
        #expect(router.shown == ["muscle-lats", "balance", "workouts"])
        #expect(interactor.trackedScreenEventNames == ["MuscleGroupsView_Appear"])
    }

    // MARK: - One muscle

    @Test("Test Weeks Short Are Counted From When It Was First Trained")
    func testWeeksUnder() {
        #expect(MuscleLoad(muscle: .chest, weekly: [0, 0, 0, 5, 4, 6]).weeksUnderBand == 3)
        #expect(MuscleLoad(muscle: .chest, weekly: [4, 12, 6, 0]).weeksUnderBand == 2)
        #expect(MuscleLoad(muscle: .chest, weekly: [4, 6, 10]).weeksUnderBand == 0)
        #expect(MuscleLoad(muscle: .chest, weekly: [0, 0]).weeksUnderBand == 0)
    }

    @Test("Test A Short Muscle Says How Many Sets Are Missing")
    func testMissing() throws {
        interactor.workoutSessions = [session("bench", sets: 4, daysAgo: 1), session("bench", sets: 4, daysAgo: 8)]
        let presenter = makeMuscle(.chest)
        #expect(presenter.missingText == "6 more")
        #expect(presenter.headline(try #require(presenter.load)) == "Under 10 for 2 weeks")
        interactor.workoutSessions = [session("bench", sets: 11, daysAgo: 1)]
        #expect(makeMuscle(.chest).missingText == nil)
    }

    @Test("Test The Strip Keeps The Least Trained First, And The One Picked")
    func testStrip() {
        interactor.workoutSessions = [session("bench", sets: 4, daysAgo: 1)]
        let presenter = makeMuscle(.neck)
        #expect(presenter.strip.map(\.muscle) == [.neck, .triceps, .chest])
        presenter.onMusclePicked(.chest)
        #expect(presenter.muscle == .chest)
        #expect(presenter.strip.map(\.muscle) == [.triceps, .chest])
        #expect(interactor.trackedEventNames == ["MuscleView_Muscle_Picked"])
        presenter.onEveryDayPressed()
        presenter.onAskCoachPressed()
        #expect(router.shown == ["days-chest", "coach"])
    }
}

struct TreemapTests {
    private let bounds = CGRect(x: 10, y: 20, width: 370, height: 448)

    @Test("Test The Tiles Fill The Room In Proportion")
    func testAreas() {
        let values: [Double] = [16, 14, 14, 13, 12, 12, 11, 10, 10, 8, 6, 6, 4, 3]
        let tiles = Treemap.tiles(values, in: bounds)
        let scale = Double(bounds.width * bounds.height) / values.reduce(0, +)
        #expect(tiles.count == values.count)
        for (tile, value) in zip(tiles, values) {
            #expect(abs(Double(tile.width * tile.height) - value * scale) < 0.01)
            #expect(bounds.insetBy(dx: -0.01, dy: -0.01).contains(tile))
            // Wide enough to read a name in.
            #expect(max(tile.width / tile.height, tile.height / tile.width) < 3)
        }
        for first in tiles.indices {
            for second in tiles.indices where second > first {
                let shared = tiles[first].intersection(tiles[second])
                #expect(shared.isNull || shared.width * shared.height < 0.01)
            }
        }
    }

    @Test("Test Nothing To Lay Out Is No Crash")
    func testNothing() {
        #expect(Treemap.tiles([], in: bounds).isEmpty)
        #expect(Treemap.tiles([4], in: bounds) == [bounds])
        #expect(Treemap.tiles([4, 2], in: .zero) == [.zero, .zero])
    }
}
