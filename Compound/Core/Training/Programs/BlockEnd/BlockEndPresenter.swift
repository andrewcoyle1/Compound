//
//  BlockEndPresenter.swift
//  Compound
//

import SwiftUI

/// A block that is done, and what comes after it. The two screens share it. One way on is picked already,
/// and nothing starts until the button. A start can be undone until the first workout of it.
@Observable
@MainActor
final class BlockEndPresenter {
    private let interactor: BlockEndInteractor
    private let router: BlockEndRouter
    private let now: () -> Date
    private let defaults: UserDefaults
    /// Its plate spins the first time the end is seen.
    private(set) var isNew = false

    /// The block as it was when the screen opened: once something starts, it no longer waits.
    let ended: EndedBlock?
    let lifts: [BlockLift]

    /// The round whose plate is lifted.
    private(set) var round: Int?
    private(set) var choice: BlockEndChoice?
    private(set) var started: Started?
    private(set) var nextUp: NextUp?
    private(set) var isStarting = false
    private(set) var breakLength = PlanBreak.week
    /// Until when they said they rest, while that is still to come.
    private(set) var restsUntil: Date?

    struct Started {
        let choice: BlockEndChoice
        let before: Macrocycle
        let after: Macrocycle
        let date: Date
    }

    /// The first workout of what was started.
    struct NextUp: Equatable {
        let name: String
        let round: Int
        let rounds: Int
        /// "Bench Press starts at 82.5 kg × 6", when the history has one.
        var opening: String?
    }

    init(interactor: BlockEndInteractor, router: BlockEndRouter, defaults: UserDefaults = .standard, now: @escaping () -> Date = { Date() }) {
        self.interactor = interactor
        self.router = router
        self.now = now
        self.defaults = defaults
        let ended = interactor.endedBlock
        self.ended = ended
        lifts = ended.map { Self.lifts(in: $0, sessions: interactor.workoutSessions) } ?? []
        choice = choices.first
        restsUntil = interactor.planBreakUntil.flatMap { $0 > now() ? $0 : nil }
    }

    private static func lifts(in ended: EndedBlock, sessions: [WorkoutSessionModel]) -> [BlockLift] {
        guard ended.isPlanDone, let first = ended.blocks.first else { return BlockLift.lifts(in: ended.block, sessions: sessions) }
        return BlockLift.lifts(
            mesocycleIds: Set(ended.blocks.map(\.mesocycleId)), from: first.startedAt, to: ended.block.endedAt, sessions: sessions
        )
    }

    // MARK: - The block

    /// A plan of several blocks is shown whole once its last is done.
    var showsWholePlan: Bool { ended.map { $0.isPlanDone && $0.blocks.count > 1 } ?? false }

    var title: String {
        guard let ended else { return "" }
        return String(localized: "\(showsWholePlan ? ended.macrocycle.name : ended.block.name), done")
    }

    var dates: String {
        guard let ended else { return "" }
        let start = showsWholePlan ? ended.blocks.first?.startedAt : nil
        return BlockWords.dates(from: start ?? ended.block.startedAt, to: ended.block.endedAt, now: now())
    }

    /// What is said under the workouts done.
    var remark: String {
        guard let block = ended?.block else { return "" }
        if let round { return BlockWords.round(round, of: block) }
        if block.isTooFewToTell { return String(localized: "Too few to say what changed. That's fine.") }
        if block.done == block.planned { return String(localized: "Every single one") }
        if block.skipped > 1 { return String(localized: "You skipped \(block.skipped). That's fine, the block still counts.") }
        return String(localized: "Tap a plate to see that round")
    }

    /// Nothing is said to have moved when there is too little to go on.
    var shownLifts: [BlockLift] { ended?.block.isTooFewToTell == true && !showsWholePlan ? [] : lifts }

    func unit(for lift: BlockLift) -> ExerciseWeightUnit { interactor.getPreference(templateId: lift.id).weightUnit }

    func onViewAppear() {
        interactor.trackScreenEvent(event: Event.onAppear(isPlanDone: ended?.isPlanDone ?? false))
        guard let block = ended?.block,
              WinsTold(defaults: defaults).isFirst("block_\(block.mesocycleId)_\(Int(block.startedAt.timeIntervalSince1970))") else { return }
        isNew = true
        interactor.celebrate(.rackPlate)
    }

    func onRoundPressed(_ number: Int) {
        round = round == number ? nil : number
    }

    func onNextPressed() {
        router.showBlockNextView(presenter: self)
    }

    // MARK: - What comes next

    /// The ways on, the one that fits first.
    var choices: [BlockEndChoice] {
        guard let ended else { return [] }
        let easy: [BlockEndChoice] = ended.block.isEasyRound ? [] : [.easyRound]
        if ended.isPlanDone { return [.planAgain] + easy + [.somethingElse, .noPlan] }
        if ended.block.isTooFewToTell { return [.again, .somethingElse, .next] }
        if let missed = ended.block.missedRounds.last { return [.next, .missedRound(missed), .again, .somethingElse] }
        return [.next] + easy + (ended.block.isEasyRound ? [.somethingElse] : [.again, .somethingElse])
    }

    func title(of choice: BlockEndChoice) -> String {
        let name = ended?.mesocycle.name ?? ""
        switch choice {
        case .next: return ended?.next?.name ?? ""
        case .easyRound: return String(localized: "An easy round first")
        case .again: return String(localized: "\(name) again")
        case .planAgain: return String(localized: "The same plan again")
        case .missedRound(let round): return String(localized: "Do round \(round) first")
        case .somethingElse: return ended?.block.isTooFewToTell == true ? String(localized: "A smaller plan") : String(localized: "Something else")
        case .noPlan: return String(localized: "No plan for now")
        }
    }

    func detail(of choice: BlockEndChoice) -> String {
        switch choice {
        case .next: return ended?.next.map(Self.size) ?? ""
        case .easyRound: return String(localized: "about half the sets, a bit lighter")
        case .again, .planAgain: return String(localized: "starts from your new weights")
        case .missedRound(let round):
            let missed = ended?.block.rounds[round - 1].planned ?? 0
            return String(localized: "\(missed) workouts you skipped")
        case .somethingElse:
            return ended?.block.isTooFewToTell == true
                ? String(localized: "one with fewer workouts a round")
                : String(localized: "pick another plan")
        case .noPlan: return String(localized: "just pick a workout each time")
        }
    }

    func symbol(of choice: BlockEndChoice) -> String {
        switch choice {
        case .next: return Symbol.macrocycle
        case .easyRound: return Symbol.nutrition
        case .again, .planAgain: return Symbol.repeatMacrocycle
        case .missedRound: return Symbol.undo
        case .somethingElse: return Symbol.search
        case .noPlan: return Symbol.pause
        }
    }

    /// "4 rounds, 3 workouts each"
    static func size(_ mesocycle: Mesocycle) -> String {
        let rounds = String(localized: "\(max(mesocycle.numMicrocycles, 1)) rounds")
        let workouts = String(localized: "\(mesocycle.workoutTemplates.count { !$0.exercises.isEmpty }) workouts")
        return String(localized: "\(rounds), \(workouts) each")
    }

    /// The button at the foot, for what is picked.
    var startTitle: String {
        let name = ended?.mesocycle.name ?? ""
        switch choice {
        case .next: return String(localized: "Start \(ended?.next?.name ?? "")")
        case .easyRound: return String(localized: "Start the Easy Round")
        case .again: return String(localized: "Start \(name) Again")
        case .planAgain: return String(localized: "Go Again")
        case .missedRound(let round): return String(localized: "Do Round \(round)")
        case .somethingElse: return String(localized: "See All Plans")
        case .noPlan, nil: return String(localized: "Train Without a Plan")
        }
    }

    /// The block the picked way on begins with, for its bar.
    var upcoming: Mesocycle? {
        guard let ended else { return nil }
        switch choice {
        case .next: return ended.next
        case .easyRound: return ended.mesocycle.easyRound(now: now())
        case .again: return ended.mesocycle
        case .planAgain:
            let first = ended.macrocycle.mesocycleIds.first { !Mesocycle.isEasyRound($0) }
            return interactor.mesocycles.first { $0.id == first }
        case .missedRound, .somethingElse, .noPlan, nil: return nil
        }
    }

    func onChoicePressed(_ picked: BlockEndChoice) {
        choice = picked
    }

    func onStartPressed() async {
        guard let choice, let ended, !isStarting else { return }
        interactor.trackEvent(event: Event.startPressed(choice))
        if choice == .somethingElse {
            router.showMesocycleLibraryView()
            return
        }
        isStarting = true
        defer { isStarting = false }
        let date = now()
        do {
            guard let after = try await interactor.startAfterBlock(choice, now: date) else { return }
            started = Started(choice: choice, before: ended.macrocycle, after: after, date: date)
            interactor.playHaptic(option: .success)
        } catch {
            fail(error, title: String(localized: "Unable to Start"))
            return
        }
        await loadNextUp()
    }

    // MARK: - A break first

    func onBreakFirstPressed() { router.showPlanBreakView(presenter: self) }

    func onBreakLengthPressed(_ length: PlanBreak) { breakLength = length }

    /// The block goes on waiting whether or not the reminder may be shown.
    func onBreakPressed() async {
        guard !isStarting else { return }
        isStarting = true
        defer { isStarting = false }
        let end = breakLength.end(from: now())
        _ = await interactor.allowsReminders()
        await interactor.startPlanBreak(until: end, next: ended?.next?.name)
        restsUntil = end
        interactor.trackEvent(event: Event.breakStarted(days: breakLength.rawValue))
        interactor.playHaptic(option: .success)
        router.dismissScreen()
    }

    // MARK: - Once it has started

    /// Undo lasts until the first workout of it is logged.
    var canUndo: Bool {
        guard let started else { return false }
        return !interactor.workoutSessions.contains { $0.isFinishedWorkout && ($0.endedAt ?? $0.dateCreated) >= started.date }
    }

    func onUndoPressed() async {
        guard let started, canUndo, !isStarting else { return }
        isStarting = true
        defer { isStarting = false }
        do {
            try await interactor.putBackMacrocycle(started.before)
            interactor.trackEvent(event: Event.undone(started.choice))
            interactor.playHaptic(option: .success)
            self.started = nil
            nextUp = nil
        } catch {
            fail(error, title: String(localized: "Unable to Undo"))
        }
    }

    func onDonePressed() {
        router.dismissScreen()
    }

    /// The first open workout, with the weight its first exercise opens on: the same prefill Start gives.
    private func loadNextUp() async {
        guard let started, started.after.status == .active, let mesocycle = startedMesocycle else { return }
        let run = MesocycleSchedule.Run(
            mesocycle: mesocycle,
            startedAt: started.after.mesocycleStartedAt,
            skips: started.after.currentSkips,
            firstMicrocycleIndex: started.after.startMicrocycleIndex ?? 0
        )
        guard let slot = MesocycleSchedule.progress(of: run, sessions: interactor.workoutSessions, now: now()).next else { return }
        var next = NextUp(name: slot.dayPlan.name, round: slot.cycleIndex + 1, rounds: max(mesocycle.numMicrocycles, 1))
        nextUp = next
        do {
            var session = try await interactor.plannedSession(for: slot.dayPlan, in: mesocycle.id, microcycleIndex: slot.cycleIndex + 1)
            if MesocycleSchedule.isDeload(cycleIndex: slot.cycleIndex + 1, of: mesocycle) {
                session.applyDeload { interactor.deloadRounding(for: $0) }
            }
            guard let first = session.exercises.first else { return }
            var unit = interactor.getPreference(templateId: first.templateId)
            unit.weightUnit = first.weightUnit ?? unit.weightUnit
            next.opening = TodaysWorkoutCardPresenter
                .targetDetail(first.workingSets.first, mode: first.trackingMode, unit: unit)
                .map { String(localized: "\(first.name) starts at \($0)") }
            nextUp = next
        } catch {
            // It says what is next without the weight.
            interactor.trackEvent(event: Event.nextUpFail(error: error))
        }
    }

    private var startedMesocycle: Mesocycle? {
        guard let started, let ended else { return nil }
        if started.choice == .easyRound { return ended.mesocycle.easyRound(now: started.date) }
        return ([ended.mesocycle] + interactor.mesocycles).first { $0.id == started.after.currentMesocycleId }
    }

    private func fail(_ error: Error, title: String) {
        interactor.trackEvent(event: Event.fail(error: error))
        interactor.playHaptic(option: .error)
        router.showAlert(title: title, error: error)
    }

    // MARK: - Events

    enum Event: LoggableEvent {
        case onAppear(isPlanDone: Bool)
        case startPressed(BlockEndChoice)
        case undone(BlockEndChoice)
        case breakStarted(days: Int)
        case nextUpFail(error: Error)
        case fail(error: Error)

        var eventName: String {
            switch self {
            case .onAppear: return "BlockEndView_Appear"
            case .startPressed: return "BlockEndView_Start_Pressed"
            case .undone: return "BlockEndView_Undo_Pressed"
            case .breakStarted: return "BlockEndView_Break_Started"
            case .nextUpFail: return "BlockEndView_NextUp_Fail"
            case .fail: return "BlockEndView_Save_Fail"
            }
        }

        var parameters: [String: Any]? {
            switch self {
            case .onAppear(let isPlanDone): return ["is_plan_done": isPlanDone]
            case .startPressed(let choice), .undone(let choice): return ["choice": String(describing: choice)]
            case .breakStarted(let days): return ["days": days]
            case .nextUpFail(let error), .fail(let error): return error.eventParameters
            }
        }

        var type: LogType {
            switch self {
            case .fail: return .severe
            case .nextUpFail: return .warning
            default: return .analytic
            }
        }
    }
}
