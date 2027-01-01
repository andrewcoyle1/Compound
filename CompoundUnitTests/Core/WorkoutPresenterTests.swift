//
//  WorkoutPresenterTests.swift
//  CompoundUnitTests
//
//  Created by Andrew Coyle on 20/09/2026.
//

import Testing
import Foundation
import SwiftUI
@testable import Compound

@MainActor
private enum LoadFixture {
    static let start = TrainingTabFixture.date(day: 2)

    static func day(_ offset: Double) -> Date { start.addingTimeInterval(offset * 86_400) }

    static func set(_ index: Int, reps: Int = 10, kilograms: Double? = 50, rpe: Double? = nil, isWarmup: Bool = false, at date: Date) -> WorkoutSetModel {
        WorkoutSetModel(
            id: "set-\(index)-\(isWarmup)", authorId: "me", index: index, reps: reps, weightKg: kilograms, rpe: rpe,
            isWarmup: isWarmup, completedAt: date, dateCreated: date
        )
    }

    static func exercise(_ name: String, sets: Int, kilograms: Double = 50, at date: Date) -> WorkoutExerciseModel {
        WorkoutExerciseModel(
            id: "\(name)-\(date.timeIntervalSince1970)", authorId: "me", templateId: name.lowercased(), name: name,
            trackingMode: .weightReps, index: 1, sets: (0..<sets).map { set($0, kilograms: kilograms, at: date) }
        )
    }

    /// Finished 45 minutes after it began, with its last set logged in time.
    static func session(
        _ template: String, on offset: Double, sets: Int = 4, kilograms: Double = 50, isEasy: Bool = false, minutes: Double = 45
    ) -> WorkoutSessionModel {
        let date = day(offset)
        var session = WorkoutSessionModel(
            id: "\(template)-\(offset)", authorId: "me", name: template, workoutTemplateId: template.lowercased(), mesocycleId: "plan",
            dateCreated: date, endedAt: date.addingTimeInterval(minutes * 60),
            exercises: [exercise("Bench Press", sets: sets, kilograms: kilograms, at: date.addingTimeInterval(1_800))]
        )
        if isEasy { session.isDeload = true }
        return session
    }
}

/// What a workout came to, and what it is held against.
@MainActor
struct WorkoutLogTests {

    @Test("Test The Usual Is The Middle Of The Last Six Times, Once There Are Two")
    func testUsual() {
        #expect(UsualLoad.usual([]) == nil)
        #expect(UsualLoad.usual([16]) == nil)
        #expect(UsualLoad.usual([16, 18]) == 17)
        #expect(UsualLoad.usual([40, 10, 12, 14, 16, 18, 20]) == 15)
        #expect(UsualLoad.beside(95, usual: 100) == .about)
        #expect(UsualLoad.beside(94, usual: 100) == .less)
        #expect(UsualLoad.beside(106, usual: 100) == .more)
    }

    @Test("Test Unfinished, Deleted And Rest Days Are Left Out")
    func testWhatIsAWorkout() {
        var deleted = LoadFixture.session("Push", on: 1)
        deleted.deletedAt = LoadFixture.start
        let live = TrainingTabFixture.session(id: "live", on: LoadFixture.start, finished: false)
        let rest = TrainingTabFixture.session(id: "rest", on: LoadFixture.start, isRestDay: true)
        #expect(WorkoutLog(sessions: [deleted, live, rest, LoadFixture.session("Push", on: 2)]).sessions.map(\.id) == ["Push-2.0"])
    }

    @Test("Test An Easy Round Is Held Against Easy Rounds Only")
    func testEasyRounds() {
        let log = WorkoutLog(sessions: [
            LoadFixture.session("Push", on: 0, sets: 8), LoadFixture.session("Push", on: 7, sets: 8),
            LoadFixture.session("Push", on: 14, sets: 4, isEasy: true), LoadFixture.session("Push", on: 21, sets: 4, isEasy: true)
        ])
        #expect(log.usual(of: "push", isEasy: false, before: LoadFixture.day(30), .hardSets) == 8)
        #expect(log.usual(of: "push", isEasy: true, before: LoadFixture.day(30), .hardSets) == 4)
        #expect(log.usual(of: "push", isEasy: true, before: LoadFixture.day(21), .hardSets) == nil)
        #expect(log.usual(of: nil, isEasy: false, before: LoadFixture.day(30), .hardSets) == nil)
    }

    @Test("Test A Clock Left Running Says Nothing About Minutes")
    func testRanOn() {
        let left = LoadFixture.session("Push", on: 0, minutes: 312)
        let fine = LoadFixture.session("Push", on: 1, minutes: 45)
        let log = WorkoutLog(sessions: [left, fine])
        #expect(log.amount(of: left, .minutes) == nil)
        #expect(log.amount(of: left, .hardSets) == 4)
        #expect(log.amount(of: fine, .minutes) == 45)
    }

    @Test("Test A Weight Far Over Anything Before Is Left Out Of The Kilos")
    func testSlip() {
        let slip = LoadFixture.session("Push", on: 1, kilograms: 1_000)
        let log = WorkoutLog(sessions: [LoadFixture.session("Push", on: 0, kilograms: 100), slip])
        #expect(log.slips[slip.id] == .init(exercise: "Bench Press", weightKg: 1_000))
        #expect(log.amount(of: slip, .kilos) == nil)
        // Three times a light weight is only a start.
        let light = WorkoutLog(sessions: [LoadFixture.session("Push", on: 0, kilograms: 5), LoadFixture.session("Push", on: 1, kilograms: 20)])
        #expect(light.slips.isEmpty)
    }

    @Test("Test What Changed Since The Last Time")
    func testChange() {
        let date = LoadFixture.start
        var last = LoadFixture.session("Push", on: 0, kilograms: 80)
        last.exercises.append(LoadFixture.exercise("Leg Curl", sets: 3, at: date))
        var now = LoadFixture.session("Push", on: 7, kilograms: 85)
        now.exercises.append(LoadFixture.exercise("Cable Fly", sets: 3, at: date))
        let change = WorkoutChange(from: last, to: now)
        #expect(change.leftOut == "Leg Curl")
        #expect(change.added == "Cable Fly")
        #expect(change.heavier == .init(exercise: "Bench Press", byKg: 5))
    }

    @Test("Test Warm-Ups And Easy Sets Are Counted Apart")
    func testTally() {
        var session = LoadFixture.session("Push", on: 0, sets: 0)
        let date = LoadFixture.start
        session.exercises[0].sets = [
            LoadFixture.set(1, isWarmup: true, at: date), LoadFixture.set(2, rpe: 8, at: date),
            LoadFixture.set(3, at: date), LoadFixture.set(4, rpe: 5, at: date)
        ]
        let tally = SetTally(session)
        #expect(tally.hard == 2)
        #expect(tally.warmUps == 1)
        #expect(tally.easy == 1)
    }

    @Test("Test A Year Counts Its Own Workouts")
    func testYear() {
        let calendar = TrainingTabFixture.calendar
        let log = WorkoutLog(sessions: [
            LoadFixture.session("Push", on: -100), LoadFixture.session("Push", on: 0),
            LoadFixture.session("Pull", on: 1), LoadFixture.session("Push", on: 31)
        ])
        let year = WorkoutYear(log: log, now: LoadFixture.day(40), calendar: calendar)
        #expect(year.year == 2026)
        #expect(year.count == 3)
        #expect(year.months[2] == 2)
        #expect(year.months[3] == 1)
        #expect(year.bestMonth == 2)
        #expect(year.hardSets == 12)
        #expect(year.minutes == 135)
        #expect(year.thisMonth == 3)
    }
}

/// The Workouts screen: each workout of the round beside its usual.
@MainActor
struct WorkoutPresenterTests {

    private final class Interactor: SpyGlobalInteractor, WorkoutInteractor, ActiveMesocycleInteractor {
        var currentUser: UserModel?
        var workoutSessions: [WorkoutSessionModel] = []
        var activeMesocycleRun: MesocycleSchedule.Run?
        var activeMesocycle: Mesocycle? { activeMesocycleRun?.mesocycle }
        var endedBlock: EndedBlock?
        var activeSession: WorkoutSessionModel?
        private(set) var started: [String] = []

        func startWorkout(for template: WorkoutTemplateModel, in mesocycleId: String?, microcycleIndex: Int?) async throws {
            started.append(template.id)
        }
        func updateActiveSession(_ session: WorkoutSessionModel) throws { }
        func deleteActiveSession() throws { }
        func skipScheduledWorkout(_ slot: MesocycleSchedule.Slot) async throws { }
        func saveWorkoutSession(_ session: WorkoutSessionModel) async throws { }
        func deleteWorkoutSession(id: String) async throws { }
    }

    private final class Router: WorkoutRouter, ActiveMesocycleRouter {
        let router: AnyRouter = TestRouting.anyRouter
        private(set) var shown: [String] = []

        func showCoach(context: CoachContext) { shown.append("coach") }
        func showWorkoutsView(delegate: WorkoutsDelegate) { shown.append("workouts") }
        func showWorkoutHistoryView() { shown.append("history") }
        func showWorkoutSessionDetailView(delegate: WorkoutSessionDetailDelegate) { shown.append("session") }
        func showMuscleGroupsView(delegate: MuscleGroupsDelegate) { shown.append("muscles") }
        func showWhatCountsView(presenter: WorkoutPresenter) { shown.append("counts") }
        func showWorkoutYearView(presenter: WorkoutPresenter) { shown.append("year") }
        func dismissLastScreen() { shown.append("back") }
        func showEditMesocycleView(delegate: EditMesocycleDelegate) { shown.append("editPlan") }
        func showWorkoutTemplateDetailView(delegate: WorkoutTemplateDetailDelegate) { shown.append("template") }
        func showWorkoutTrackerView() { shown.append("tracker") }
    }

    private let interactor = Interactor()
    private let router = Router()

    /// Push, Pull and Legs, begun the day before the first session.
    private func usePlan(rounds: Int = 6, deload: DeloadType = .none) {
        let days = ["Push", "Pull", "Legs"].map { name in
            WorkoutTemplateModel(
                id: name.lowercased(), authorId: "me", name: name, dateCreated: .distantPast,
                exercises: [WorkoutTemplateExercise(exercise: .mock, setRestTimers: false)]
            )
        }
        let plan = Mesocycle(
            id: "plan", authorId: "me", name: "Build", icon: "dumbbell", colour: "#FF0000", numMicrocycles: rounds, deload: deload,
            workoutTemplates: days, dateCreated: LoadFixture.day(-1)
        )
        interactor.activeMesocycleRun = MesocycleSchedule.Run(mesocycle: plan, startedAt: LoadFixture.day(-1))
    }

    private func makePresenter(_ sessions: [WorkoutSessionModel], now offset: Double) -> WorkoutPresenter {
        interactor.workoutSessions = sessions
        let now = LoadFixture.day(offset)
        return WorkoutPresenter(
            interactor: interactor, router: router, plan: ActiveMesocyclePresenter(interactor: interactor, router: router),
            calendar: TrainingTabFixture.calendar, now: { now }
        )
    }

    /// Two full rounds, a day apart, then what is given.
    private func twoRounds(_ more: [WorkoutSessionModel] = []) -> [WorkoutSessionModel] {
        ["Push", "Pull", "Legs", "Push", "Pull", "Legs"].enumerated().map { LoadFixture.session($1, on: Double($0)) } + more
    }

    @Test("Test The First Workouts Are Where The Usual Starts")
    func testFirst() {
        usePlan()
        let presenter = makePresenter([LoadFixture.session("Push", on: 0)], now: 0.5)
        let page = presenter.page(presenter.log)
        #expect(page.subtitle == "round 1, 1 of 3 done")
        #expect(page.rows.map(\.day).suffix(2) == ["next", "later"])
        #expect(page.total == 4)
        #expect(presenter.caption(page) == "This is where your usual starts")
        #expect(presenter.note(page)?.title == "Your usual comes later")
    }

    @Test("Test A Round Is Held Against The Same Workouts' Last Times")
    func testBesideUsual() throws {
        usePlan()
        let presenter = makePresenter(twoRounds([LoadFixture.session("Push", on: 6, sets: 6)]), now: 6.5)
        let page = presenter.page(presenter.log)
        let push = try #require(page.done.first)
        #expect(page.done.count == 1)
        #expect(push.usual == 4)
        #expect(presenter.caption(page) == "2 sets more than usual, 1 workout in")
        #expect(presenter.note(page) == nil)
        #expect(presenter.notes(of: push, log: presenter.log).first?.title == "2 sets more than usual")
        // The next one is an outline as wide as its own usual.
        #expect(page.rows[1].usual == 4)
        #expect(page.rows[1].parts.isEmpty)
        #expect(presenter.footTitle(page) == "Start Pull")
    }

    @Test("Test The First Round Back From A Break Isn't Compared")
    func testBack() {
        usePlan()
        let presenter = makePresenter(twoRounds([LoadFixture.session("Push", on: 40, sets: 2)]), now: 40.5)
        let page = presenter.page(presenter.log)
        #expect(page.done.allSatisfy { $0.usual == nil })
        #expect(presenter.caption(page) == "Back after 5 weeks")
    }

    @Test("Test An Easy Round Says It Is Meant To Be Less")
    func testEasy() {
        usePlan(rounds: 3, deload: .end)
        let presenter = makePresenter(twoRounds([LoadFixture.session("Push", on: 6, sets: 2, isEasy: true)]), now: 6.5)
        let page = presenter.page(presenter.log)
        #expect(presenter.caption(page) == "Fewer on purpose")
        #expect(page.done.first?.usual == nil)
    }

    @Test("Test Without A Plan It Goes By Weeks, And A Week Under Way Isn't Called Less")
    func testWeeks() {
        let sessions = [0, 1, 7, 8].map { LoadFixture.session("Push", on: $0) }
        let less = makePresenter(sessions + [LoadFixture.session("Pull", on: 14)], now: 14.5)
        var page = less.page(less.log)
        #expect(!page.hasPlan)
        #expect(page.usualWeek == 8)
        #expect(less.caption(page) == "Most weeks come to 8 sets")
        #expect(less.footTitle(page) == "Start Workout")

        let more = makePresenter(sessions + [LoadFixture.session("Pull", on: 14, sets: 10)], now: 14.5)
        page = more.page(more.log)
        #expect(more.caption(page) == "2 sets more than most weeks")
    }

    @Test("Test A Clock Left Running Is Asked About In Minutes Only")
    func testClock() throws {
        usePlan()
        let presenter = makePresenter([LoadFixture.session("Push", on: 0, minutes: 312)], now: 0.5)
        presenter.onMeasurePicked(.minutes)
        let row = try #require(presenter.page(presenter.log).done.first)
        #expect(row.amount == nil)
        #expect(presenter.notes(of: row, log: presenter.log).count == 1)
        presenter.onMeasurePicked(.hardSets)
        #expect(presenter.page(presenter.log).done.first?.amount == 4)
    }

    @Test("Test Tapping A Workout Opens It And Tapping Again Closes It")
    func testPicking() throws {
        usePlan()
        let presenter = makePresenter([LoadFixture.session("Push", on: 0)], now: 0.5)
        let page = presenter.page(presenter.log)
        presenter.onRowPressed(page.rows[1])
        #expect(presenter.pickedId == nil)
        presenter.onRowPressed(page.rows[0])
        #expect(presenter.pickedId == page.rows[0].id)
        presenter.onSeeWorkoutPressed(page.rows[0])
        #expect(router.shown == ["session"])
        presenter.onRowPressed(page.rows[0])
        #expect(presenter.pickedId == nil)
    }

    @Test("Test The Button Starts The Next Workout")
    func testStart() async {
        usePlan()
        let presenter = makePresenter([LoadFixture.session("Push", on: 0)], now: 0.5)
        presenter.onFootPressed(presenter.page(presenter.log))
        #expect(await TestManagers.eventually { self.interactor.started == ["pull"] })
        #expect(await TestManagers.eventually { self.router.shown == ["tracker"] })
    }

    @Test("Test The Pages Behind It Close To The Workouts, Not To Progress")
    func testItsPagesCloseToTheWorkouts() {
        let presenter = makePresenter([], now: 0)
        presenter.onWhatCountsPressed()
        presenter.onDonePressed()
        presenter.onYearPressed()
        presenter.onDonePressed()
        #expect(router.shown == ["counts", "back", "year", "back"])
    }

    @Test("Test Appearing Is Tracked Once")
    func testAppearing() {
        let presenter = makePresenter([], now: 0)
        presenter.onViewAppear()
        #expect(interactor.trackedScreenEventNames == ["WorkoutView_Appear"])
        #expect(presenter.caption(presenter.page(presenter.log)) == "Nothing yet this week")
    }
}
