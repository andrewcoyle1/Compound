//
//  PlanStopPresenter.swift
//  Compound
//

import SwiftUI

@MainActor
protocol PlanStopInteractor: GlobalInteractor {
    var activeMesocycle: Mesocycle? { get }
    var activeMesocycleRun: MesocycleSchedule.Run? { get }
    var currentMacrocycle: Macrocycle? { get }
    var mesocycles: [Mesocycle] { get }
    var workoutSessions: [WorkoutSessionModel] { get }
    var undoneBlock: UndoneBlock? { get }
    func pausePlan() async throws
    func passOverBlock() async throws
    func easeRound() async throws
    func reopenBlock(_ undone: UndoneBlock) async throws
}

extension CoreInteractor: PlanStopInteractor { }

@MainActor
protocol PlanStopRouter: GlobalRouter {
    func showEditMesocycleView(delegate: EditMesocycleDelegate)
    func showMesocycleLibraryView()
}

extension CoreRouter: PlanStopRouter { }

struct PlanStopDelegate {
    enum Reason: String {
        case hurt, enough
    }

    let reason: Reason
}

/// Leaving a plan before its block is done: something hurts, or it is enough. Nothing changes until the
/// button, and every workout done stays.
@Observable
@MainActor
final class PlanStopPresenter {

    enum Choice: Hashable {
        case pause, leaveOut, easyRound
        case goOn, another, noPlan
    }

    let reason: PlanStopDelegate.Reason
    let mesocycle: Mesocycle?
    /// The next block of the plan.
    let next: Mesocycle?
    /// The 1-based round under way, and the workouts done in the block.
    let round: Int
    let done: Int
    private(set) var choice: Choice
    private(set) var isSaving = false

    private let interactor: PlanStopInteractor
    private let router: PlanStopRouter

    init(interactor: PlanStopInteractor, router: PlanStopRouter, delegate: PlanStopDelegate) {
        self.interactor = interactor
        self.router = router
        reason = delegate.reason
        mesocycle = interactor.activeMesocycle
        let progress = interactor.activeMesocycleRun.map { MesocycleSchedule.progress(of: $0, sessions: interactor.workoutSessions) }
        round = (progress?.currentCycleIndex ?? 0) + 1
        done = progress?.cycles.joined().count { !$0.isRest && $0.completedSessionId != nil } ?? 0
        let plan = interactor.currentMacrocycle
        next = plan.flatMap { plan in
            plan.mesocycleIds.dropFirst(plan.mesocycleIndex + 1).lazy
                .compactMap { id in interactor.mesocycles.first { $0.id == id } }.first
        }
        choice = delegate.reason == .hurt ? .pause : next == nil ? .another : .goOn
    }

    var rounds: Int { max(mesocycle?.numMicrocycles ?? 1, 1) }

    var choices: [Choice] {
        switch reason {
        case .hurt: return [.pause, .leaveOut, .easyRound]
        case .enough: return (next == nil ? [] : [.goOn]) + [.another, .noPlan]
        }
    }

    var title: String { reason == .hurt ? String(localized: "Something hurts?") : String(localized: "Stop here?") }

    var line: String {
        reason == .hurt
            ? String(localized: "Your plan can wait as long as it takes.")
            : String(localized: "\(done) workouts done. They all stay.")
    }

    func title(of choice: Choice) -> String {
        switch choice {
        case .pause: return String(localized: "Pause the plan")
        case .leaveOut: return String(localized: "Leave out some moves")
        case .easyRound: return String(localized: "Do an easy round")
        case .goOn: return String(localized: "Go on to \(next?.name ?? "")")
        case .another: return String(localized: "Change to another plan")
        case .noPlan: return String(localized: "No plan for now")
        }
    }

    func detail(of choice: Choice) -> String? {
        switch choice {
        case .pause: return String(localized: "it keeps your place")
        case .leaveOut: return String(localized: "take out or swap what hurts, keep the rest")
        case .easyRound: return String(localized: "half the sets in round \(round)")
        case .goOn:
            let left = rounds - round + 1
            return String(localized: "skip the last \(left) rounds")
        case .another: return nil
        case .noPlan: return String(localized: "it keeps your place")
        }
    }

    func symbol(of choice: Choice) -> String {
        switch choice {
        case .pause: return Symbol.pause
        case .leaveOut: return Symbol.edit
        case .easyRound: return Symbol.nutrition
        case .goOn: return Symbol.macrocycle
        case .another: return Symbol.search
        case .noPlan: return Symbol.workout
        }
    }

    var actionTitle: String {
        switch choice {
        case .pause: return String(localized: "Pause the Plan")
        case .leaveOut: return String(localized: "Open the Plan")
        case .easyRound: return String(localized: "Make It Easy")
        case .goOn: return String(localized: "Go to \(next?.name ?? "")")
        case .another: return String(localized: "See All Plans")
        case .noPlan: return String(localized: "Train Without a Plan")
        }
    }

    func onViewAppear() { interactor.trackScreenEvent(event: Event.onAppear(reason)) }

    func onChoicePressed(_ picked: Choice) {
        choice = picked
        interactor.playHaptic(option: .selection)
    }

    func onKeepGoingPressed() { router.dismissScreen() }

    func onActionPressed() async {
        guard !isSaving else { return }
        interactor.trackEvent(event: Event.chosen(choice))
        isSaving = true
        defer { isSaving = false }
        do {
            switch choice {
            case .pause, .noPlan: try await interactor.pausePlan()
            case .easyRound: try await interactor.easeRound()
            case .goOn: try await interactor.passOverBlock()
            case .another:
                router.showMesocycleLibraryView()
                return
            case .leaveOut:
                if let mesocycle { router.showEditMesocycleView(delegate: EditMesocycleDelegate(mesocycle: mesocycle)) }
                return
            }
            interactor.playHaptic(option: .success)
            router.dismissScreen()
        } catch {
            interactor.trackEvent(event: Event.fail(error))
            interactor.playHaptic(option: .error)
            router.showAlert(title: String(localized: "Unable to Change Your Plan"), error: error)
        }
    }

    enum Event: LoggableEvent {
        case onAppear(PlanStopDelegate.Reason)
        case chosen(Choice)
        case fail(Error)

        var eventName: String {
            switch self {
            case .onAppear: return "PlanStopView_Appear"
            case .chosen: return "PlanStopView_Chosen"
            case .fail: return "PlanStopView_Fail"
            }
        }

        var parameters: [String: Any]? {
            switch self {
            case .onAppear(let reason): return ["reason": reason.rawValue]
            case .chosen(let choice): return ["choice": String(describing: choice)]
            case .fail(let error): return error.eventParameters
            }
        }

        var type: LogType {
            if case .fail = self { return .severe }
            return .analytic
        }
    }
}

/// The last workout of a block was deleted after the plan had moved on: do it again, or leave it counted.
@Observable
@MainActor
final class UndoneBlockPresenter {
    /// As it was when the screen opened.
    let undone: UndoneBlock?
    private(set) var countsIt = false
    private(set) var isSaving = false

    private let interactor: PlanStopInteractor
    private let router: PlanStopRouter
    private let counted: CountedBlocks

    init(interactor: PlanStopInteractor, router: PlanStopRouter, defaults: UserDefaults = .standard) {
        self.interactor = interactor
        self.router = router
        undone = interactor.undoneBlock
        counted = CountedBlocks(defaults: defaults)
    }

    var workout: String { undone?.open.dayPlan.name ?? "" }

    var actionTitle: String { countsIt ? String(localized: "Count It as Done") : String(localized: "Do \(workout)") }

    func onPicked(countsIt: Bool) {
        self.countsIt = countsIt
        interactor.playHaptic(option: .selection)
    }

    func onActionPressed() async {
        guard let undone, !isSaving else { return }
        isSaving = true
        defer { isSaving = false }
        do {
            if countsIt { counted.add(undone.block) } else { try await interactor.reopenBlock(undone) }
            interactor.playHaptic(option: .success)
            router.dismissScreen()
        } catch {
            interactor.trackEvent(event: PlanStopPresenter.Event.fail(error))
            router.showAlert(title: String(localized: "Unable to Change Your Plan"), error: error)
        }
    }
}

/// The blocks said to be done although a workout of theirs was deleted. Kept on this phone.
@MainActor
struct CountedBlocks {
    var defaults: UserDefaults = .standard
    private static let key = "blocks_counted_as_done"

    func contains(_ block: FinishedBlock) -> Bool { (defaults.stringArray(forKey: Self.key) ?? []).contains(block.id) }

    func add(_ block: FinishedBlock) {
        defaults.set((defaults.stringArray(forKey: Self.key) ?? []).filter { $0 != block.id } + [block.id], forKey: Self.key)
    }
}
