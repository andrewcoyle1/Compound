//
//  TrainingListsPresenterTests.swift
//  CompoundUnitTests
//
//  What the Workouts and Exercises lists say about each thing in them, and in what order.
//

import Testing
import Foundation
@testable import Compound

@MainActor
private enum Lists {
    static let now = TrainingTabFixture.date(day: 11, hour: 18)

    static func exercise(_ name: String, _ muscles: [Muscles: MuscleTargetType] = [:]) -> ExerciseModel {
        TrainingTabFixture.exercise(name, muscles: muscles)
    }

    static func day(_ name: String, isRest: Bool = false) -> WorkoutTemplateModel {
        WorkoutTemplateModel(
            id: name.lowercased(), authorId: "me", name: name,
            exercises: isRest ? [] : [WorkoutTemplateExercise(exercise: exercise("Lift for \(name)"), setRestTimers: false)]
        )
    }

    static func plan(_ name: String, days: [WorkoutTemplateModel], rounds: Int = 2) -> Mesocycle {
        Mesocycle(
            id: name.lowercased(), authorId: "me", name: name, icon: "dumbbell", colour: "#FF0000", numMicrocycles: rounds,
            workoutTemplates: days, dateCreated: TrainingTabFixture.date(day: 1)
        )
    }

    static func session(_ day: WorkoutTemplateModel, on date: Date, planId: String? = nil, exercises: [WorkoutExerciseModel] = []) -> WorkoutSessionModel {
        WorkoutSessionModel(
            id: "\(day.id)-\(Int(date.timeIntervalSince1970))", authorId: "me", name: day.name, workoutTemplateId: day.id, mesocycleId: planId,
            dateCreated: date, endedAt: date.addingTimeInterval(3600), exercises: exercises
        )
    }

    static func logged(_ name: String, load: Double?, reps: Int) -> WorkoutExerciseModel {
        let date = TrainingTabFixture.date(day: 9)
        return WorkoutExerciseModel(
            id: UUID().uuidString, authorId: "me", templateId: name.lowercased(), name: name, trackingMode: .weightReps, index: 1,
            sets: [WorkoutSetModel(
                id: UUID().uuidString, authorId: "me", index: 1, reps: reps, weightKg: load, isWarmup: false, completedAt: date, dateCreated: date
            )]
        )
    }
}

// MARK: - Workouts

@MainActor
struct WorkoutsListTests {

    private final class ListInteractor: SpyGlobalInteractor, WorkoutListInteractorBuilder {
        var currentUser: UserModel? = UserModel(userId: "me")
        var userWorkoutTemplates: [WorkoutTemplateModel] = []
        var systemWorkoutTemplates: [WorkoutTemplateModel] = []
        var allWorkoutTemplates: [WorkoutTemplateModel] { userWorkoutTemplates + systemWorkoutTemplates }
        var mesocycles: [Mesocycle] = []
    }

    private final class ListRouter: WorkoutListRouterBuilder {
        let router: AnyRouter = TestRouting.anyRouter
        func showDevSettingsView() { }
        func showCreateWorkoutView(delegate: CreateWorkoutDelegate) { }
        func showWorkoutTemplateDetailView(delegate: WorkoutTemplateDetailDelegate) { }
    }

    private struct Screen {
        let presenter: WorkoutsPresenter
        let list: WorkoutListPresenterBuilder
        let plan: Mesocycle
    }

    /// Following "Push Pull", with Push done yesterday; another plan, an own workout and a ready-made one.
    private func makeScreen() -> Screen {
        let push = Lists.day("Push")
        let plan = Lists.plan("Push Pull", days: [push, Lists.day("Pull")])
        let listInteractor = ListInteractor()
        listInteractor.userWorkoutTemplates = [Lists.day("Arms")]
        listInteractor.systemWorkoutTemplates = [Lists.day("Full Body")]
        listInteractor.mesocycles = [Lists.plan("Legs Only", days: [Lists.day("Legs")]), plan]
        let interactor = TrainingWorkoutsLibraryPresenterTests.Interactor()
        interactor.activeMesocycleRun = MesocycleSchedule.Run(mesocycle: plan, startedAt: TrainingTabFixture.date(day: 1))
        interactor.workoutSessions = [Lists.session(push, on: TrainingTabFixture.date(day: 10), planId: plan.id)]
        let presenter = WorkoutsPresenter(interactor: interactor, router: TrainingWorkoutsLibraryPresenterTests.Router())
        presenter.onViewAppear()
        return Screen(presenter: presenter, list: WorkoutListPresenterBuilder(interactor: listInteractor, router: ListRouter()), plan: plan)
    }

    @Test("Test The Plan Followed Comes First Then Your Own")
    func testThePlanFollowedComesFirstThenYourOwn() {
        let screen = makeScreen()

        #expect(screen.presenter.groups(from: screen.list).map(\.title) == ["Push Pull", "Your Workouts", "Legs Only", "Ready Made"])

        screen.presenter.scope = .plan
        #expect(screen.presenter.groups(from: screen.list).map(\.title) == ["Push Pull"])
    }

    @Test("Test Search Leaves Out Groups With Nothing In Them")
    func testSearchLeavesOutGroupsWithNothingInThem() {
        let screen = makeScreen()

        screen.list.searchText = "arms"

        #expect(screen.presenter.groups(from: screen.list).map(\.id) == ["own"])
    }

    @Test("Test A Workout Says When It Was Done Or That It Is Next")
    func testAWorkoutSaysWhenItWasDoneOrThatItIsNext() throws {
        let screen = makeScreen()
        let groups = screen.presenter.groups(from: screen.list)
        let plan = try #require(groups.first)
        let own = try #require(groups.first { $0.id == "own" })

        #expect(screen.presenter.detail(of: plan.workouts[0], in: plan, now: Lists.now).hasSuffix("· yesterday"))
        #expect(screen.presenter.detail(of: plan.workouts[1], in: plan, now: Lists.now).hasSuffix("· next up"))
        #expect(!screen.presenter.detail(of: own.workouts[0], in: own, now: Lists.now).contains("·"))
    }
}

// MARK: - Exercises

@MainActor
struct ExercisesListTests {

    private func makePresenter(_ sessions: [WorkoutSessionModel], unit: ExerciseWeightUnit = .kilograms) -> ExercisesPresenter {
        let interactor = ExercisesPresenterTests.Interactor()
        interactor.workoutSessions = sessions
        interactor.weightUnit = unit
        let presenter = ExercisesPresenter(interactor: interactor, router: ExercisesPresenterTests.Router())
        presenter.onViewAppear()
        return presenter
    }

    @Test("Test Exercises Done Lately Come First Then By Name")
    func testExercisesDoneLatelyComeFirstThenByName() {
        let day = Lists.day("Push")
        let presenter = makePresenter([
            Lists.session(day, on: TrainingTabFixture.date(day: 2), exercises: [Lists.logged("Squat", load: 100, reps: 5)]),
            Lists.session(day, on: TrainingTabFixture.date(day: 9), exercises: [Lists.logged("Row", load: 60, reps: 5)])
        ])

        let shown = presenter.shown(["Curl", "Squat", "Bench", "Row"].map { Lists.exercise($0) })

        #expect(shown.map(\.name) == ["Row", "Squat", "Bench", "Curl"])
    }

    @Test("Test What A Search Found Keeps Its Order")
    func testWhatASearchFoundKeepsItsOrder() {
        let day = Lists.day("Push")
        let presenter = makePresenter([
            Lists.session(day, on: TrainingTabFixture.date(day: 2), exercises: [Lists.logged("Squat", load: 100, reps: 5)])
        ])

        let shown = presenter.shown(["Curl", "Squat"].map { Lists.exercise($0) }, isSearching: true)

        #expect(shown.map(\.name) == ["Curl", "Squat"])
    }

    /// The estimate is from the last time, not the best ever: it is what they can lift now.
    @Test("Test The Estimated Max Is From The Last Time")
    func testTheEstimatedMaxIsFromTheLastTime() {
        let day = Lists.day("Push")
        let sessions = [
            Lists.session(day, on: TrainingTabFixture.date(day: 2), exercises: [Lists.logged("Squat", load: 140, reps: 1)]),
            Lists.session(day, on: TrainingTabFixture.date(day: 9), exercises: [Lists.logged("Squat", load: 100, reps: 1), Lists.logged("Plank", load: nil, reps: 5)])
        ]
        let squat = Lists.exercise("Squat")

        let latest = ExerciseOneRMAggregator.estimated1RM(of: Lists.logged("Squat", load: 100, reps: 1).sets[0])
        #expect(makePresenter(sessions).maxes["squat"] == latest)
        #expect(makePresenter(sessions).estimatedMax(of: squat)?.hasSuffix(" kg") == true)
        #expect(makePresenter(sessions, unit: .pounds).estimatedMax(of: squat)?.hasSuffix(" lb") == true)
        #expect(makePresenter(sessions).estimatedMax(of: Lists.exercise("Plank")) == nil)
        #expect(makePresenter(sessions).estimatedMax(of: Lists.exercise("Curl")) == nil)
    }

    /// By what it is mainly for, so a bench press is under Chest and not Arms.
    @Test("Test An Area Holds What Mainly Trains It")
    func testAnAreaHoldsWhatMainlyTrainsIt() {
        let bench = Lists.exercise("Bench", [.chest: .primary, .triceps: .secondary])
        let curl = Lists.exercise("Curl", [.biceps: .primary])
        let presenter = makePresenter([])

        presenter.area = .chest
        #expect(presenter.shown([bench, curl]).map(\.name) == ["Bench"])
        presenter.area = .arms
        #expect(presenter.shown([bench, curl]).map(\.name) == ["Curl"])
        presenter.area = .all
        #expect(presenter.shown([bench, curl]).count == 2)
    }

    /// A muscle in no area would hide its exercises from every one but All.
    @Test("Test Every Muscle Is In One Area")
    func testEveryMuscleIsInOneArea() {
        for muscle in Muscles.allCases {
            let exercise = Lists.exercise("Any", [muscle: .primary])
            #expect(BodyArea.allCases.count { $0 != .all && $0.trains(exercise) } == 1, "\(muscle)")
        }
    }
}
