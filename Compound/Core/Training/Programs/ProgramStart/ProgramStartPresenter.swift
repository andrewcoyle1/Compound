//
//  ProgramStartPresenter.swift
//  Compound
//

import SwiftUI

struct ProgramStartDelegate {
    let macrocycle: Macrocycle
    /// The block to start at, by its place in the program.
    var place = 0
    /// Called once the sheet is closed, with the way back.
    var onStarted: @MainActor (ProgramChange) -> Void = { _ in }
}

@MainActor
protocol ProgramStartInteractor: GlobalInteractor {
    var mesocycles: [Mesocycle] { get }
    var currentMacrocycle: Macrocycle? { get }
    var activeMesocycle: Mesocycle? { get }
    var programSnapshot: ProgramSnapshot { get }
    func putBackPrograms(_ before: ProgramSnapshot) async throws
    func startMacrocycle(_ macrocycle: Macrocycle, atMesocycle mesocycleIndex: Int, microcycle microcycleIndex: Int) async throws
}

extension CoreInteractor: ProgramStartInteractor { }

@MainActor
protocol ProgramStartRouter: GlobalRouter { }

extension CoreRouter: ProgramStartRouter { }

/// Starts a program where the person says they are. The sheet shows even for a single round when it would stop
/// another program, because that is worth reading first.
@Observable
@MainActor
final class ProgramStartPresenter {
    private let interactor: ProgramStartInteractor
    private let router: ProgramStartRouter
    private let delegate: ProgramStartDelegate

    private let program: Program
    /// An easy round isn't a place to start: it goes when the program starts again.
    let blocks: [Program.Block]
    private(set) var place: Int
    /// 0-based.
    private(set) var round = 0
    private(set) var isStarting = false

    init(interactor: ProgramStartInteractor, router: ProgramStartRouter, delegate: ProgramStartDelegate) {
        self.interactor = interactor
        self.router = router
        self.delegate = delegate
        program = Program(delegate.macrocycle, mesocycles: interactor.mesocycles)
        let blocks = program.blocks.filter { !Mesocycle.isEasyRound($0.mesocycle.id) }
        self.blocks = blocks
        place = blocks.contains { $0.place == delegate.place } ? delegate.place : blocks.first?.place ?? 0
    }

    func onViewAppear() { interactor.trackScreenEvent(event: Event.onAppear) }
    func dismiss() { router.dismissEnvironment() }

    // MARK: - Where

    var block: Program.Block? { blocks.first { $0.place == place } }

    func onBlockPressed(_ block: Program.Block) {
        place = block.place
        round = 0
        interactor.playHaptic(option: .selection)
    }

    func onRoundPressed(_ round: Int) {
        self.round = round
        interactor.playHaptic(option: .selection)
    }

    /// "4 rounds", or that it counts as done for one before the start.
    func detail(of block: Program.Block) -> String {
        block.place < place ? String(localized: "counts as done") : block.mesocycle.roundsText
    }

    // MARK: - What it does

    private var isFollowing: Bool { interactor.currentMacrocycle?.id == delegate.macrocycle.id }

    /// What is followed now and stops, or moves. Nil when nothing is.
    var note: (title: String, detail: String)? {
        if isFollowing {
            return (String(localized: "You’re following this one"), String(localized: "Your place in it moves. Your workouts stay."))
        }
        let current = interactor.currentMacrocycle.map { Program($0, mesocycles: interactor.mesocycles).name }
        guard let name = current ?? interactor.activeMesocycle?.name else { return nil }
        return (String(localized: "\(name) stops here"), String(localized: "Its workouts stay in your history."))
    }

    private var isFromBeginning: Bool { round == 0 && place == blocks.first?.place }

    /// "Start at Strength, Round 3"
    var mainTitle: String {
        guard !isFromBeginning, let block else { return String(localized: "Start from the Beginning") }
        return String(localized: "Start at \(block.mesocycle.name), Round \(round + 1)")
    }

    func onStartPressed() async {
        guard !isStarting else { return }
        isStarting = true
        defer { isStarting = false }
        let before = interactor.programSnapshot
        interactor.trackEvent(event: Event.start(place: place, round: round))
        do {
            try await interactor.startMacrocycle(delegate.macrocycle, atMesocycle: place, microcycle: round)
            interactor.trackEvent(event: Event.startSuccess)
            interactor.playHaptic(option: .success)
            router.dismissEnvironment()
            delegate.onStarted(ProgramChange(kind: .started) { [interactor] in try await interactor.putBackPrograms(before) })
        } catch {
            interactor.trackEvent(event: Event.startFail(error: error))
            interactor.playHaptic(option: .error)
            router.showAlert(title: String(localized: "Unable to Start Program"), error: error)
        }
    }
}

extension ProgramStartPresenter {
    enum Event: LoggableEvent {
        case onAppear
        case start(place: Int, round: Int)
        case startSuccess
        case startFail(error: Error)

        /// The names starting had on the page before, so that its figures carry on.
        var eventName: String {
            switch self {
            case .onAppear: return "ProgramStartView_Appear"
            case .start: return "MacrocycleDetailView_Start"
            case .startSuccess: return "MacrocycleDetailView_Start_Success"
            case .startFail: return "MacrocycleDetailView_Start_Fail"
            }
        }

        var parameters: [String: Any]? {
            switch self {
            case .start(let place, let round): return ["start_mesocycle_index": place, "start_microcycle_index": round]
            case .startFail(let error): return error.eventParameters
            default: return nil
            }
        }

        var type: LogType {
            if case .startFail = self { return .severe }
            return .analytic
        }
    }
}
