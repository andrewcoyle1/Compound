//
//  BlockEndTests.swift
//  CompoundUnitTests
//

import Foundation
import Testing
@testable import Compound

/// A block that is done: what is kept of it, what moved in it, and what the plan becomes with each way on.
@MainActor
struct BlockEndTests {

    private static let start = Date(timeIntervalSince1970: 1_750_000_000)

    private static func day(_ number: Double) -> Date { start.addingTimeInterval(number * 86_400) }

    private static func block(_ id: String, rounds: Int = 2, deload: DeloadType = .none) -> Mesocycle {
        Mesocycle(
            id: id, authorId: "me", name: id.capitalized, icon: "dumbbell", colour: "#FF0000", numMicrocycles: rounds, deload: deload,
            workoutTemplates: ["a", "b"].map { slot in
                WorkoutTemplateModel(
                    id: "\(id)-\(slot)", authorId: "me", name: slot,
                    exercises: [WorkoutTemplateExercise(exercise: .mock, setRestTimers: false)]
                )
            },
            dateCreated: start
        )
    }

    private static func session(
        _ block: Mesocycle, _ slot: String, day number: Double, kilograms: Double = 80, reps: Int = 8, isDeload: Bool = false
    ) -> WorkoutSessionModel {
        let date = day(number)
        let set = WorkoutSetModel(
            id: UUID().uuidString, authorId: "me", index: 1, reps: reps, weightKg: kilograms, isWarmup: false, completedAt: date, dateCreated: date
        )
        var session = WorkoutSessionModel(
            authorId: "me", name: slot, workoutTemplateId: "\(block.id)-\(slot)", mesocycleId: block.id, dateCreated: date, endedAt: date,
            exercises: [
                WorkoutExerciseModel(
                    id: UUID().uuidString, authorId: "me", templateId: "bench", name: "Bench Press", trackingMode: .weightReps, index: 1,
                    imageName: nil, sets: [set]
                )
            ]
        )
        session.isDeload = isDeload ? true : nil
        return session
    }

    private static func plan(_ ids: [String], skips: [CycleSkip] = []) -> Macrocycle {
        var plan = Macrocycle(
            id: "plan", authorId: "me", name: "Plan", mesocycleIds: ids, mesocycleStartedAt: start, dateCreated: start, dateModified: start
        )
        plan.skips = skips
        return plan
    }

    private static func skip(round: Int, position: Int, of block: Mesocycle) -> CycleSkip {
        CycleSkip(
            mesocycleIndex: 0, cycleIndex: round - 1, position: position, templateId: block.workoutTemplates[position].id, date: day(9)
        )
    }

    private func ended(_ plan: Macrocycle, blocks: [Mesocycle], sessions: [WorkoutSessionModel]) -> EndedBlock? {
        let run = blocks.first { $0.id == plan.currentMesocycleId }.map {
            MesocycleSchedule.Run(mesocycle: $0, startedAt: plan.mesocycleStartedAt, skips: plan.currentSkips)
        }
        return EndedBlock(macrocycle: plan, run: run, mesocycles: blocks, sessions: sessions, now: Self.day(10))
    }

    /// Four workouts, all of a two-round block.
    private func everything(of block: Mesocycle) -> [WorkoutSessionModel] {
        [("a", 1.0), ("b", 2), ("a", 3), ("b", 4)].map { Self.session(block, $0.0, day: $0.1, kilograms: 75 + $0.1 * 2.5) }
    }

    // MARK: - Left early

    @Test("Test A Plan Put Away Says Where It Waits, And Going On Loses Nothing")
    func testPausing() throws {
        let build = Self.block("build", rounds: 4)
        let sessions = Array(everything(of: build).prefix(3))
        let away = Self.plan(["build"]).stopped(now: Self.day(5))
        let paused = try #require(PausedPlan(macrocycles: [away], mesocycles: [build], sessions: sessions, now: Self.day(6)))
        #expect(paused.round == 2)
        #expect(paused.done == 3)

        let again = away.carriedOn(now: Self.day(7))
        #expect(again.status == .active)
        #expect(MesocycleSchedule.progress(of: again.run(of: build), sessions: sessions, now: Self.day(7)).next?.dayPlan.name == "b")
        // Nothing to come back to while another is followed, or with nothing done.
        #expect(PausedPlan(macrocycles: [away, again], mesocycles: [build], sessions: sessions, now: Self.day(7)) == nil)
        #expect(PausedPlan(macrocycles: [away], mesocycles: [build], sessions: [], now: Self.day(7)) == nil)
    }

    @Test("Test Passing Over The Rest Ends The Block And Keeps What Was Done")
    func testPassingOver() throws {
        let build = Self.block("build")
        let strength = Self.block("strength")
        let sessions = Array(everything(of: build).prefix(2))
        let over = Self.plan(["build", "strength"]).skippingTheRest(of: build, sessions: sessions, now: Self.day(5))
        let waiting = try #require(ended(over, blocks: [build, strength], sessions: sessions))
        #expect(waiting.block.done == 2)
        #expect(waiting.block.skipped == 2)
        #expect(waiting.nextIndex == 1)
    }

    @Test("Test An Easy Round Halves That Round Alone")
    func testEasing() throws {
        var build = Self.block("build", rounds: 4)
        let usual = (1...4).map { SetTarget(setNumber: $0, minReps: 6, maxReps: 8, rirTarget: 2) }
        build.workoutTemplates[0].exercises[0].setTargets = usual
        let exercise = build.easing(round: 2).workoutTemplates[0].exercises[0]
        #expect(exercise.setTargets(forMicrocycle: 1).count == 4)
        #expect(exercise.setTargets(forMicrocycle: 2).count == 2)
        #expect(exercise.setTargets(forMicrocycle: 3) == usual)
        // The last round has none after it to put back.
        #expect(build.easing(round: 4).workoutTemplates[0].exercises[0].setTargetsByMicrocycle.map(\.fromMicrocycle) == [4])
    }

    @Test("Test A Deleted Last Workout Opens The Block Again, After The Plan Moved On")
    func testUndone() throws {
        let build = Self.block("build")
        let strength = Self.block("strength")
        let sessions = everything(of: build)
        let block = try #require(ended(Self.plan(["build", "strength"]), blocks: [build, strength], sessions: sessions)?.block)
        let moved = Self.plan(["build", "strength"]).keeping(block).goingOn(to: 1, now: Self.day(5))
        let since = Self.session(strength, "a", day: 6)
        #expect(UndoneBlock(macrocycle: moved, mesocycles: [build, strength], sessions: sessions + [since], now: Self.day(7)) == nil)

        let left = Array(sessions.dropLast()) + [since]
        let undone = try #require(UndoneBlock(macrocycle: moved, mesocycles: [build, strength], sessions: left, now: Self.day(7)))
        #expect(undone.open.dayPlan.name == "b")
        #expect(undone.sinceDone == 1)

        let again = moved.reopening(block, now: Self.day(7))
        #expect(again.mesocycleIndex == 0)
        #expect(again.mesocycleStartedAt == Self.start)
        #expect(again.finishedBlocks?.isEmpty == true)
        #expect(ended(again, blocks: [build, strength], sessions: left) == nil)
    }

    // MARK: - What is kept

    @Test("Test A Block Is Kept With Its Rounds Once Nothing Is Open")
    func testABlockIsKept() throws {
        let build = Self.block("build")
        let sessions = everything(of: build)
        #expect(ended(Self.plan(["build"]), blocks: [build], sessions: Array(sessions.prefix(3))) == nil)

        let block = try #require(ended(Self.plan(["build"]), blocks: [build], sessions: sessions)?.block)
        #expect(block.rounds == [FinishedRound(planned: 2, done: 2, skipped: 0, sets: 2), FinishedRound(planned: 2, done: 2, skipped: 0, sets: 2)])
        #expect(block.startedAt == Self.start)
        #expect(block.endedAt == Self.day(4))
        #expect(block.missedRounds.isEmpty)
        #expect(!block.isTooFewToTell)
    }

    @Test("Test Skipped Workouts End A Block, And Under Half Done Is Too Few To Tell")
    func testSkippedWorkouts() throws {
        let build = Self.block("build")
        let skips = [Self.skip(round: 1, position: 1, of: build), Self.skip(round: 2, position: 0, of: build), Self.skip(round: 2, position: 1, of: build)]
        let block = try #require(ended(Self.plan(["build"], skips: skips), blocks: [build], sessions: [Self.session(build, "a", day: 1)])?.block)
        #expect(block.done == 1)
        #expect(block.skipped == 3)
        #expect(block.missedRounds == [2])
        #expect(block.isTooFewToTell)
        #expect(block.endedAt == Self.day(9))
    }

    @Test("Test The Next Block Is The Next One That Still Exists")
    func testTheNextBlock() throws {
        let build = Self.block("build")
        let strength = Self.block("strength")
        let sessions = everything(of: build)
        let waiting = try #require(ended(Self.plan(["build", "deleted", "strength"]), blocks: [build, strength], sessions: sessions))
        #expect(waiting.next?.id == "strength")
        #expect(waiting.nextIndex == 2)
        #expect(!waiting.isPlanDone)

        let last = try #require(ended(Self.plan(["build", "deleted"]), blocks: [build], sessions: sessions))
        #expect(last.isPlanDone)
        #expect(last.blocks.map(\.mesocycleId) == ["build"])
    }

    // MARK: - What moved

    @Test("Test A Lift Is Its Heaviest Set The First And The Last Time, Without The Easy Rounds")
    func testLifts() throws {
        let build = Self.block("build")
        var sessions = everything(of: build)
        sessions.append(Self.session(build, "a", day: 5, kilograms: 40, isDeload: true))
        let lifts = BlockLift.lifts(mesocycleIds: ["build"], from: Self.start, to: Self.day(6), sessions: sessions)
        let bench = try #require(lifts.first)
        #expect(lifts.count == 1)
        #expect(bench.first == BlockLift.Best(kilograms: 77.5, reps: 8))
        #expect(bench.last == BlockLift.Best(kilograms: 85, reps: 8))
        #expect(!bench.isTheSame)
        // Done once, there is nothing to compare.
        #expect(BlockLift.lifts(mesocycleIds: ["build"], from: Self.start, to: Self.day(1.5), sessions: sessions).isEmpty)
    }

    // MARK: - What the plan becomes

    @Test("Test Going On Starts The Next Block From Its First Round")
    func testGoingOn() {
        var plan = Self.plan(["build", "strength"], skips: [Self.skip(round: 1, position: 0, of: Self.block("build"))])
        plan.startMicrocycleIndex = 1
        let next = plan.goingOn(to: 1, now: Self.day(5))
        #expect(next.currentMesocycleId == "strength")
        #expect(next.mesocycleStartedAt == Self.day(5))
        #expect(next.startMicrocycleIndex == nil)
        #expect(next.status == .active)
        #expect(next.skips.count == 1)
    }

    @Test("Test An Easy Round Comes Between Two Blocks And Leaves Once It Is Done")
    func testEasyRound() {
        let build = Self.block("build", deload: .end)
        let easy = build.easyRound(now: Self.day(5))
        #expect(easy.numMicrocycles == 1)
        #expect(MesocycleSchedule.isDeload(cycleIndex: 1, of: easy))
        #expect(Mesocycle.isEasyRound(easy.id))

        let resting = Self.plan(["build", "strength"]).withEasyRound(easy.id, now: Self.day(5))
        #expect(resting.mesocycleIds == ["build", easy.id, "strength"])
        #expect(resting.currentMesocycleId == easy.id)

        let after = resting.goingOn(to: 2, now: Self.day(8))
        #expect(after.mesocycleIds == ["build", "strength"])
        #expect(after.currentMesocycleId == "strength")
        #expect(resting.repeated(now: Self.day(8)).mesocycleIds == ["build", "strength"])
    }

    @Test("Test Doing The Same Block Again Forgets Its Skips And Keeps What Was Done")
    func testDoingAgain() throws {
        let build = Self.block("build")
        let plan = Self.plan(["build"], skips: [Self.skip(round: 2, position: 1, of: build)])
        let block = try #require(ended(plan, blocks: [build], sessions: Array(everything(of: build).prefix(3)))?.block)
        let again = plan.keeping(block).doingAgain(now: Self.day(10))
        #expect(again.currentSkips.isEmpty)
        #expect(again.finishedBlocks == [block])
        #expect(ended(again, blocks: [build], sessions: everything(of: build)) == nil)
    }

    @Test("Test A Missed Round Can Be Done After All")
    func testReopening() throws {
        let build = Self.block("build")
        let plan = Self.plan(["build"], skips: [Self.skip(round: 2, position: 0, of: build), Self.skip(round: 2, position: 1, of: build)])
        let sessions = Array(everything(of: build).prefix(2))
        let block = try #require(ended(plan, blocks: [build], sessions: sessions)?.block)
        let open = plan.keeping(block).reopening(round: 2, now: Self.day(10))
        #expect(open.skips.isEmpty)
        #expect(open.finishedBlocks?.isEmpty == true)
        #expect(ended(open, blocks: [build], sessions: sessions) == nil)
    }
}

/// The two screens after a block: what is offered first, starting it, and undoing it.
@MainActor
struct BlockEndPresenterTests {

    private final class Interactor: SpyGlobalInteractor, BlockEndInteractor {
        var endedBlock: EndedBlock?
        var finishedBlocks: [FinishedBlock] = []
        var workoutSessions: [WorkoutSessionModel] = []
        var mesocycles: [Mesocycle] = []
        var startError: Error?
        private(set) var started: [BlockEndChoice] = []
        private(set) var putBack: [Macrocycle] = []

        func startAfterBlock(_ choice: BlockEndChoice, now: Date) async throws -> Macrocycle? {
            if let startError { throw startError }
            started.append(choice)
            guard let ended = endedBlock else { return nil }
            return ended.nextIndex.map { ended.macrocycle.goingOn(to: $0, now: now) } ?? ended.macrocycle.stopped(now: now)
        }
        var planBreakUntil: Date?
        func allowsReminders() async -> Bool { false }
        func startPlanBreak(until date: Date, next: String?) async { planBreakUntil = date }
        func putBackMacrocycle(_ before: Macrocycle) async throws { putBack.append(before) }
        func getPreference(templateId: String) -> ExerciseUnitPreference { ExerciseUnitPreference(exerciseModelId: templateId) }
        func plannedSession(for template: WorkoutTemplateModel, in mesocycleId: String?, microcycleIndex: Int?) async throws -> WorkoutSessionModel {
            throw URLError(.notConnectedToInternet)
        }
        func deloadRounding(for exercise: WorkoutExerciseModel) -> (Double) -> Double { { $0 } }
    }

    private final class Router: BlockEndRouter {
        let router: AnyRouter = TestRouting.anyRouter
        private(set) var shown: [String] = []
        private(set) var alerts: [String] = []
        func showBlockNextView(presenter: BlockEndPresenter) { shown.append("next") }
        func showPlanBreakView(presenter: BlockEndPresenter) { shown.append("break") }
        func dismissScreen() { shown.append("dismiss") }
        func showMesocycleLibraryView() { shown.append("library") }
        func showAlert(title: String, error: Error) { alerts.append(title) }
    }

    private struct Screen {
        let presenter: BlockEndPresenter
        let interactor: Interactor
        let router: Router
    }

    private static let now = Date(timeIntervalSince1970: 1_760_000_000)

    private func mesocycle(_ id: String) -> Mesocycle {
        Mesocycle(
            id: id, authorId: "me", name: id.capitalized, icon: "dumbbell", colour: "#FF0000", numMicrocycles: 4,
            workoutTemplates: [WorkoutTemplateModel(id: "\(id)-a", authorId: "me", name: "Push", exercises: [WorkoutTemplateExercise(exercise: .mock, setRestTimers: false)])]
        )
    }

    private func makeScreen(next: String? = "strength", rounds: [FinishedRound]? = nil, id: String = "build") -> Screen {
        let start = Self.now.addingTimeInterval(-30 * 86_400)
        let ids = [id] + [next].compactMap { $0 }
        let interactor = Interactor()
        interactor.mesocycles = ids.map(mesocycle)
        interactor.endedBlock = EndedBlock(
            macrocycle: Macrocycle(id: "plan", authorId: "me", name: "Plan", mesocycleIds: ids, mesocycleStartedAt: start),
            mesocycle: mesocycle(id),
            block: FinishedBlock(
                mesocycleId: id, name: id.capitalized, iteration: 1, startedAt: start, endedAt: Self.now,
                rounds: rounds ?? Array(repeating: FinishedRound(planned: 3, done: 3, skipped: 0, sets: 40), count: 4)
            ),
            next: next.map(mesocycle),
            nextIndex: next == nil ? nil : 1
        )
        let router = Router()
        return Screen(presenter: BlockEndPresenter(
            interactor: interactor, router: router, defaults: TestManagers.scratchDefaults("block-end"), now: { Self.now }
        ), interactor: interactor, router: router)
    }

    @Test("Test What Is Offered Fits What Was Done")
    func testChoices() {
        let done = FinishedRound(planned: 3, done: 3, skipped: 0, sets: 40)
        let missed = FinishedRound(planned: 3, done: 0, skipped: 3, sets: 0)
        #expect(makeScreen().presenter.choices == [.next, .easyRound, .again, .somethingElse])
        #expect(makeScreen(rounds: [missed, done, missed, missed]).presenter.choices == [.again, .somethingElse, .next])
        #expect(makeScreen(rounds: [done, missed, done, done]).presenter.choices == [.next, .missedRound(2), .again, .somethingElse])
        #expect(makeScreen(next: nil).presenter.choices == [.planAgain, .easyRound, .somethingElse, .noPlan])
        // One easy round is enough.
        #expect(makeScreen(id: "easy-round-build").presenter.choices == [.next, .somethingElse])
    }

    @Test("Test The Plate Of A Finished Block Plays Once")
    func testThePlatePlaysOnce() {
        let screen = makeScreen()
        screen.presenter.onViewAppear()
        screen.presenter.onViewAppear()
        #expect(screen.interactor.celebrated == [.rackPlate])
        #expect(screen.presenter.isNew)
    }

    @Test("Test The First Way On Is Picked And Nothing Starts By Itself")
    func testNothingStartsByItself() {
        let screen = makeScreen()
        screen.presenter.onViewAppear()
        screen.presenter.onNextPressed()
        #expect(screen.presenter.choice == .next)
        #expect(screen.interactor.started.isEmpty)
        #expect(screen.router.shown == ["next"])
    }

    @Test("Test A Break Leaves The Block Waiting, Even With Notifications Off")
    func testABreak() async throws {
        let screen = makeScreen()
        screen.presenter.onBreakFirstPressed()
        screen.presenter.onBreakLengthPressed(.threeDays)
        await screen.presenter.onBreakPressed()
        let until = try #require(screen.presenter.restsUntil)
        #expect(until == PlanBreak.threeDays.end(from: Self.now))
        #expect(screen.interactor.planBreakUntil == until)
        #expect(screen.interactor.started.isEmpty)
        #expect(screen.router.shown == ["break", "dismiss"])
    }

    @Test("Test Starting It Shows The First Workout, Even Without Its Weight")
    func testStarting() async {
        let screen = makeScreen()
        await screen.presenter.onStartPressed()
        #expect(screen.interactor.started == [.next])
        #expect(screen.presenter.nextUp == BlockEndPresenter.NextUp(name: "Push", round: 1, rounds: 4))
        #expect(screen.presenter.canUndo)
    }

    @Test("Test Undo Puts The Plan Back, And Is Gone After A Workout")
    func testUndo() async {
        let screen = makeScreen()
        await screen.presenter.onStartPressed()
        await screen.presenter.onUndoPressed()
        #expect(screen.interactor.putBack.map(\.currentMesocycleId) == ["build"])
        #expect(screen.presenter.started == nil)

        await screen.presenter.onStartPressed()
        let later = Self.now.addingTimeInterval(3_600)
        screen.interactor.workoutSessions = [WorkoutSessionModel(authorId: "me", name: "Push", dateCreated: later, endedAt: later, exercises: [])]
        #expect(!screen.presenter.canUndo)
        await screen.presenter.onUndoPressed()
        #expect(screen.interactor.putBack.count == 1)
    }

    @Test("Test Something Else Opens The Library And Starts Nothing")
    func testSomethingElse() async {
        let screen = makeScreen()
        screen.presenter.onChoicePressed(.somethingElse)
        await screen.presenter.onStartPressed()
        #expect(screen.router.shown == ["library"])
        #expect(screen.interactor.started.isEmpty)
    }

    @Test("Test A Start That Fails Says So And Leaves The Choice")
    func testFailure() async {
        let screen = makeScreen()
        screen.interactor.startError = URLError(.cannotWriteToFile)
        await screen.presenter.onStartPressed()
        #expect(screen.router.alerts.count == 1)
        #expect(screen.presenter.started == nil)
        #expect(screen.presenter.choice == .next)
    }
}
