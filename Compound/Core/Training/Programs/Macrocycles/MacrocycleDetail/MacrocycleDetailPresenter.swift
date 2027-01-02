//
//  MacrocycleDetailPresenter.swift
//  Compound
//
//  One program: its name and its blocks in order. Everything done here is saved at once and can be undone.
//  What is done and the block under way stay where they are; `Macrocycle+Blocks` has the rules.
//

import SwiftUI

struct MacrocycleDetailDelegate {
    let macrocycle: Macrocycle
    /// What was done to it on the page before, to undo here.
    var change: ProgramChange?
}

@Observable
@MainActor
class MacrocycleDetailPresenter {
    private let interactor: MacrocycleDetailInteractor
    private let router: MacrocycleDetailRouter
    private let opened: Macrocycle

    /// The last thing saved, until the next one or until this page is left.
    private(set) var change: ProgramChange?
    private(set) var isSaving = false
    var isNaming = false
    /// The block whose name is being typed, by its place.
    var namingPlace: Int?

    init(interactor: MacrocycleDetailInteractor, router: MacrocycleDetailRouter, delegate: MacrocycleDetailDelegate) {
        self.interactor = interactor
        self.router = router
        opened = delegate.macrocycle
        change = delegate.change
    }

    func onViewAppear() { interactor.trackScreenEvent(event: Event.onAppear) }
    func onViewDisappear() { interactor.trackEvent(event: Event.onDisappear) }

    // MARK: - What it says

    var program: Program { interactor.program(opened) }
    private var macrocycle: Macrocycle { program.macrocycle }
    private var progress: MesocycleSchedule.Progress? { interactor.progress(of: program) }

    var isFollowed: Bool { macrocycle.isFollowed }

    /// "6 rounds, done", "Now, round 3 of 4", "3 rounds, 3 workouts each"
    func detail(of block: Program.Block) -> String {
        let rounds = block.mesocycle.roundsText
        switch program.state(of: block) {
        case .done: return String(localized: "\(rounds), done")
        case .now:
            guard let progress, !progress.isMesocycleComplete else { return String(localized: "\(rounds), done") }
            return String(localized: "Now, round \(progress.currentCycleIndex + 1) of \(block.rounds)")
        case .later: return String(localized: "\(rounds), \(block.mesocycle.workoutsText) each")
        }
    }

    var footFigure: (figure: String, detail: String) {
        guard isFollowed else {
            return (program.rounds.formatted(), program.rounds == 1 ? String(localized: "round") : String(localized: "rounds"))
        }
        let toGo = program.workoutsToGo(progress: progress)
        return (toGo.formatted(), Program.toGoUnit(toGo))
    }

    var canMoveAny: Bool { program.blocks.contains { canMove($0, by: 1) } }

    // MARK: - The one thing to do

    enum Main { case nextWorkout, whatNext, start }

    var main: Main {
        guard isFollowed else { return .start }
        return interactor.endedBlock == nil ? .nextWorkout : .whatNext
    }

    func onMainPressed() {
        switch main {
        case .start: start(at: 0)
        case .whatNext:
            change = nil
            router.showBlockEndView()
        case .nextWorkout:
            let delegate = WorkoutTemplateDetailDelegate(
                nextIn: interactor.activeMesocycleRun, sessions: interactor.workoutSessions, ask: interactor.lighterAsk
            ) { [weak self] in
                Task { @MainActor in self?.router.showWorkoutTrackerView() }
            }
            guard let delegate else { return }
            change = nil
            router.showWorkoutTemplateDetailView(delegate: delegate)
        }
    }

    // MARK: - Its name

    func onInfoPressed() { router.showProgramWords() }

    func onRenamePressed() {
        change = nil
        isNaming = true
    }

    func onRenamed(_ name: String) async {
        // A program of one block goes by the block's name.
        if program.isSingle, let block = program.blocks.first(where: { !Mesocycle.isEasyRound($0.mesocycle.id) }) {
            return await onRenamed(block, to: name)
        }
        var renamed = macrocycle
        renamed.name = name
        await save(renamed, as: .renamed)
    }

    // MARK: - A block

    func onBlockPressed(_ block: Program.Block) {
        guard namingPlace == nil, !isNaming else {
            endNaming()
            return
        }
        change = nil
        router.showEditMesocycleView(delegate: EditMesocycleDelegate(mesocycle: block.mesocycle, macrocycle: macrocycle, place: block.place))
    }

    func onRenamePressed(_ block: Program.Block) {
        change = nil
        namingPlace = block.place
    }

    func endNaming() {
        isNaming = false
        namingPlace = nil
    }

    /// The other programs the name being typed shows in too.
    var othersWithName: [String] {
        guard let block = program.blocks.first(where: { $0.place == namingPlace }) else { return [] }
        return interactor.otherPrograms(with: block.mesocycle.id, than: macrocycle.id)
    }

    func onRenamed(_ block: Program.Block, to name: String) async {
        let id = block.mesocycle.id, before = block.mesocycle.name
        await perform(ProgramChange(kind: .renamed) { [interactor] in try await interactor.renameBlock(id, to: before) }) { [interactor] in
            try await interactor.renameBlock(id, to: name)
        }
    }

    /// The place a block would take. An easy round or a block that is gone may lie between.
    private func target(of block: Program.Block, by step: Int) -> Int? {
        let blocks = program.blocks
        guard let row = blocks.firstIndex(where: { $0.place == block.place }), blocks.indices.contains(row + step) else { return nil }
        return blocks[row + step].place
    }

    func canMove(_ block: Program.Block, by step: Int) -> Bool {
        target(of: block, by: step).map { macrocycle.canMoveBlock(from: block.place, to: $0) } ?? false
    }

    func onMovePressed(_ block: Program.Block, by step: Int) async {
        guard let target = target(of: block, by: step) else { return }
        await move(from: block.place, to: target)
    }

    func onDropped(_ dragged: String, on block: Program.Block) async {
        guard let place = Int(dragged) else { return }
        await move(from: place, to: block.place)
    }

    private func move(from place: Int, to target: Int) async {
        guard macrocycle.canMoveBlock(from: place, to: target) else { return }
        await save(macrocycle.movingBlock(from: place, to: target), as: .moved)
    }

    func canTakeOut(_ block: Program.Block) -> Bool { macrocycle.canTakeOutBlock(at: block.place) }

    func onTakeOutPressed(_ block: Program.Block) async {
        guard canTakeOut(block) else { return }
        await save(macrocycle.takingOutBlock(at: block.place), as: .takenOut)
    }

    func onAddPressed() {
        change = nil
        router.showNewProgramView(delegate: NewProgramDelegate(purpose: .block(onPicked: { [weak self] mesocycle in
            Task { await self?.add(mesocycle) }
        })))
    }

    func add(_ mesocycle: Mesocycle) async {
        await save(macrocycle.addingBlock(mesocycle.id), as: .added)
    }

    // MARK: - Starting it

    func onStartPressed(at block: Program.Block) { start(at: block.place) }
    func onStartAgainPressed() { start(at: 0) }

    private func start(at place: Int) {
        change = nil
        router.showProgramStartView(delegate: ProgramStartDelegate(macrocycle: macrocycle, place: place) { [weak self] change in
            self?.change = change
        })
    }

    // MARK: - Saving

    private func save(_ macrocycle: Macrocycle, as kind: ProgramChange.Kind) async {
        let before = interactor.programSnapshot
        await perform(ProgramChange(kind: kind) { [interactor] in try await interactor.putBackPrograms(before) }) { [interactor] in
            try await interactor.saveMacrocycle(macrocycle)
        }
    }

    private func perform(_ change: ProgramChange, _ write: () async throws -> Void) async {
        guard !isSaving else { return }
        isSaving = true
        defer { isSaving = false }
        interactor.trackEvent(event: Event.saveStart(change.kind))
        do {
            try await write()
            interactor.trackEvent(event: Event.saveSuccess(change.kind))
            interactor.playHaptic(option: .success)
            self.change = change
        } catch {
            interactor.trackEvent(event: Event.saveFail(error: error))
            interactor.playHaptic(option: .error)
            router.showAlert(title: String(localized: "Unable to Save Program"), error: error)
        }
    }

    func onUndoPressed() async {
        guard let change, !isSaving else { return }
        isSaving = true
        defer { isSaving = false }
        do {
            try await change.undo()
            self.change = nil
            interactor.playHaptic(option: .success)
        } catch {
            interactor.trackEvent(event: Event.saveFail(error: error))
            interactor.playHaptic(option: .error)
            router.showAlert(title: String(localized: "Unable to Save Program"), error: error)
        }
    }

    func onDeletePressed() {
        router.showDeleteProgramAlert(program) { [weak self] in await self?.delete() }
    }

    func delete() async {
        interactor.trackEvent(event: Event.deleteStart)
        do {
            try await interactor.deleteProgram(macrocycle)
            interactor.trackEvent(event: Event.deleteSuccess)
            interactor.playHaptic(option: .success)
            router.dismissScreen()
        } catch {
            interactor.trackEvent(event: Event.deleteFail(error: error))
            interactor.playHaptic(option: .error)
            router.showAlert(title: String(localized: "Unable to Delete Program"), error: error)
        }
    }
}

extension MacrocycleDetailPresenter {
    enum Event: LoggableEvent {
        case onAppear
        case onDisappear
        case saveStart(ProgramChange.Kind)
        case saveSuccess(ProgramChange.Kind)
        case saveFail(error: Error)
        case deleteStart
        case deleteSuccess
        case deleteFail(error: Error)

        var eventName: String {
            switch self {
            case .onAppear:      return "MacrocycleDetailView_Appear"
            case .onDisappear:   return "MacrocycleDetailView_Disappear"
            case .saveStart:     return "MacrocycleDetailView_Save_Start"
            case .saveSuccess:   return "MacrocycleDetailView_Save_Success"
            case .saveFail:      return "MacrocycleDetailView_Save_Fail"
            case .deleteStart:   return "MacrocycleDetailView_Delete_Start"
            case .deleteSuccess: return "MacrocycleDetailView_Delete_Success"
            case .deleteFail:    return "MacrocycleDetailView_Delete_Fail"
            }
        }

        var parameters: [String: Any]? {
            switch self {
            case .saveStart(let kind), .saveSuccess(let kind): return ["change": String(describing: kind)]
            case .saveFail(let error), .deleteFail(let error): return error.eventParameters
            default: return nil
            }
        }

        var type: LogType {
            switch self {
            case .saveFail, .deleteFail: return .severe
            default:                     return .analytic
            }
        }
    }
}
