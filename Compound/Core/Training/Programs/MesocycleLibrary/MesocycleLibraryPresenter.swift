//
//  MesocycleLibraryPresenter.swift
//  Compound
//
//  Created by Andrew Coyle on 21/10/2025.
//

import SwiftUI

@Observable
@MainActor
class MesocycleLibraryPresenter {
    private let interactor: MesocycleLibraryInteractor
    private let router: MesocycleLibraryRouter
    private let delegate: MesocycleLibraryDelegate

    let shelves: BlockShelves

    init(
        interactor: MesocycleLibraryInteractor,
        router: MesocycleLibraryRouter,
        delegate: MesocycleLibraryDelegate = MesocycleLibraryDelegate()
    ) {
        self.interactor = interactor
        self.router = router
        self.delegate = delegate
        shelves = BlockShelves(interactor: interactor)
    }

    func onViewAppear() { interactor.trackScreenEvent(event: Event.onAppear) }
    func onViewDisappear() { interactor.trackEvent(event: Event.onDisappear) }

    // MARK: - The program being followed

    /// An account from before programs follows a block with none around it yet, which shows as one.
    var following: Program? {
        let macrocycle = interactor.currentMacrocycle ?? interactor.activeMesocycleRun.map { run in
            Macrocycle(
                id: run.mesocycle.id, authorId: run.mesocycle.authorId, name: run.mesocycle.name, mesocycleIds: [run.mesocycle.id],
                mesocycleStartedAt: run.startedAt, startMicrocycleIndex: run.firstMicrocycleIndex, skips: run.skips
            )
        }
        let program = macrocycle.map { Program($0, mesocycles: interactor.mesocycles) }
        return program?.blocks.isEmpty == false ? program : nil
    }

    private var progress: MesocycleSchedule.Progress? { following.flatMap { interactor.progress(of: $0) } }

    /// "Strength, round 3 of 4", or "Round 3 of 8" for a program of one block.
    var followingDetail: String {
        guard let program = following, let block = program.blocks.first(where: { program.state(of: $0) == .now }) else { return "" }
        let name = block.mesocycle.name
        guard let progress, !progress.isMesocycleComplete else { return String(localized: "\(name), done") }
        let round = progress.currentCycleIndex + 1
        return program.isSingle ? String(localized: "Round \(round) of \(block.rounds)") : String(localized: "\(name), round \(round) of \(block.rounds)")
    }

    var workoutsToGo: Int { following?.workoutsToGo(progress: progress) ?? 0 }

    func strip(of program: Program) -> [BlockStrip.Item] {
        let progress = interactor.progress(of: program)
        return program.blocks.map { block in
            BlockStrip.Item(
                id: block.place, name: block.mesocycle.name, rounds: block.rounds,
                fraction: program.fraction(of: block, progress: progress), isCurrent: program.state(of: block) == .now
            )
        }
    }

    // MARK: - The others

    var programs: [Program] {
        Program.list(interactor.macrocycles, mesocycles: interactor.mesocycles).filter { $0.id != following?.id }
    }

    /// The first two of a shelf, or up to four ready-made ones while nothing is followed.
    func few(of shelf: BlockShelf) -> [Mesocycle] {
        Array(shelves.blocks(on: shelf).prefix(shelf == .readyMade && following == nil ? 4 : 2))
    }

    func showsAll(of shelf: BlockShelf) -> Bool { shelves.blocks(on: shelf).count > few(of: shelf).count }

    var hasFinishedBlocks: Bool { !interactor.finishedBlocks.isEmpty }

    // MARK: - Opening one

    func onProgramPressed(_ program: Program) {
        router.showMacrocycleDetailView(delegate: MacrocycleDetailDelegate(macrocycle: program.macrocycle))
    }

    func onBlockPressed(_ mesocycle: Mesocycle, on shelf: BlockShelf) {
        switch shelf {
        case .readyMade:
            router.showPrebuiltMesocycleDetailView(
                delegate: PrebuiltMesocycleDetailDelegate(mesocycle: mesocycle, leavesLibrary: delegate.isPicking)
            )
        case .yours: router.showEditMesocycleView(delegate: EditMesocycleDelegate(mesocycle: mesocycle))
        }
    }

    func onAllPressed(_ shelf: BlockShelf) { router.showLibraryBlocksView(delegate: delegate, shelf: shelf) }
    func onFinishedPressed() { router.showFinishedBlocksView() }
    func onImportProgramPressed() { router.showImportProgramView() }

    func onNewProgramPressed() {
        router.showNewProgramView(delegate: NewProgramDelegate(purpose: .program(onMade: { [weak self] macrocycle in
            self?.router.showMacrocycleDetailView(delegate: MacrocycleDetailDelegate(macrocycle: macrocycle))
        })))
    }

    func onSharePressed(_ mesocycle: Mesocycle) {
        router.showShareToFollowerView(delegate: ShareToFollowerDelegate(payload: .mesocycle(mesocycle)))
    }

    // MARK: - Deleting

    func onDeletePressed(_ program: Program) {
        router.showDeleteProgramAlert(program) { [weak self] in await self?.delete(program) }
    }

    func delete(_ program: Program) async {
        interactor.trackEvent(event: Event.deleteProgramStart)
        do {
            try await interactor.deleteProgram(program.macrocycle)
            interactor.trackEvent(event: Event.deleteProgramSuccess)
            interactor.playHaptic(option: .success)
        } catch {
            interactor.trackEvent(event: Event.deleteProgramFail(error: error))
            interactor.playHaptic(option: .error)
            router.showAlert(title: String(localized: "Unable to Delete Program"), error: error)
        }
    }

    func showDeleteAlert(mesocycle: Mesocycle) {
        let isFollowed = mesocycle.id == interactor.activeMesocycleRun?.mesocycle.id
        router.showAlert(
            title: String(localized: "Delete Block?"),
            subtitle: isFollowed
                ? String(localized: "You’re following “\(mesocycle.name)”. It leaves every program it is in, and this can't be undone.")
                : String(localized: "“\(mesocycle.name)” leaves every program it is in, and this can't be undone."),
            buttons: {
                AnyView(
                    Group {
                        Button("Cancel", role: .cancel) { }
                        Button("Delete", role: .destructive) {
                            Task {
                                await self.deleteMesocycle(mesocycle)
                            }
                        }
                    }
                )
            }
        )
    }

    func deleteMesocycle(_ mesocycle: Mesocycle) async {
        interactor.trackEvent(event: Event.deleteMesocycleStart)
        do {
            try await interactor.deleteMesocycle(mesocycleId: mesocycle.id)
            interactor.trackEvent(event: Event.deleteMesocycleSuccess)
        } catch {
            interactor.trackEvent(event: Event.deleteMesocycleFail(error: error))
            // The block is still listed after a failed delete, so say so rather than leave the
            // confirmation looking like it did nothing.
            router.showSimpleAlert(title: String(localized: "Unable to Delete Block"), subtitle: String(localized: "Please try again."))
        }
    }
}

extension MesocycleLibraryPresenter {
    enum Event: LoggableEvent {
        case onAppear
        case onDisappear
        case deleteProgramStart
        case deleteProgramSuccess
        case deleteProgramFail(error: Error)
        case deleteMesocycleStart
        case deleteMesocycleSuccess
        case deleteMesocycleFail(error: Error)

        /// "DeleteProgram" is a block here: it was called that before programs held blocks, and its figures carry on.
        var eventName: String {
            switch self {
            case .onAppear:             return "TrainingProgramLibraryView_Appear"
            case .onDisappear:          return "TrainingProgramLibraryView_Disappear"
            case .deleteProgramStart:   return "MacrocycleDetailView_Delete_Start"
            case .deleteProgramSuccess: return "MacrocycleDetailView_Delete_Success"
            case .deleteProgramFail:    return "MacrocycleDetailView_Delete_Fail"
            case .deleteMesocycleStart:   return "TrainingProgramLibraryView_DeleteProgram_Start"
            case .deleteMesocycleSuccess: return "TrainingProgramLibraryView_DeleteProgram_Success"
            case .deleteMesocycleFail:    return "TrainingProgramLibraryView_DeleteProgram_Fail"
            }
        }

        var parameters: [String: Any]? {
            switch self {
            case .deleteMesocycleFail(let error), .deleteProgramFail(let error): return error.eventParameters
            default: return nil
            }
        }

        var type: LogType {
            switch self {
            case .deleteMesocycleFail, .deleteProgramFail: return .severe
            default: return .analytic
            }
        }
    }
}
