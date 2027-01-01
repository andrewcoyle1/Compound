//
//  NewProgramPresenter.swift
//  Compound
//

import SwiftUI

struct NewProgramDelegate {
    enum Purpose {
        /// A program from its first block. Handed on once the page is closed, to open it.
        case program(onMade: @MainActor (Macrocycle) -> Void)
        /// One more block for a program. Handed on once the page is closed.
        case block(onPicked: @MainActor (Mesocycle) -> Void)
    }

    let purpose: Purpose
}

@MainActor
protocol NewProgramRouter: GlobalRouter {
    func showNewProgramBlocksView(delegate: NewProgramDelegate, shelf: BlockShelf)
    func showPrebuiltMesocycleDetailView(delegate: PrebuiltMesocycleDetailDelegate)
    func showCreateMesocycleView(delegate: CreateMesocycleDelegate)
    func showMesocycleDesignView(delegate: MesocycleDesignDelegate)
    func showImportProgramView(delegate: ImportProgramDelegate)
}

extension CoreRouter: NewProgramRouter { }

/// Picks the first block of a program, or one more for a program there is.
@Observable
@MainActor
final class NewProgramPresenter {
    private let interactor: MesocycleLibraryInteractor
    private let router: NewProgramRouter
    private let delegate: NewProgramDelegate

    let shelves: BlockShelves
    private(set) var isSaving = false

    init(interactor: MesocycleLibraryInteractor, router: NewProgramRouter, delegate: NewProgramDelegate) {
        self.interactor = interactor
        self.router = router
        self.delegate = delegate
        shelves = BlockShelves(interactor: interactor)
    }

    func onViewAppear() { interactor.trackScreenEvent(event: Event.onAppear(isAdding: isAdding)) }
    func onClosePressed() { router.dismissEnvironment() }

    var isAdding: Bool {
        if case .block = delegate.purpose { return true }
        return false
    }

    func few(of shelf: BlockShelf) -> [Mesocycle] { Array(shelves.blocks(on: shelf).prefix(2)) }
    func showsAll(of shelf: BlockShelf) -> Bool { shelves.blocks(on: shelf).count > 2 }
    func onAllPressed(_ shelf: BlockShelf) { router.showNewProgramBlocksView(delegate: delegate, shelf: shelf) }

    // MARK: - Picking one

    func onBlockPressed(_ mesocycle: Mesocycle, on shelf: BlockShelf) async {
        switch (shelf, delegate.purpose) {
        case (.readyMade, .program):
            router.showPrebuiltMesocycleDetailView(delegate: PrebuiltMesocycleDetailDelegate(mesocycle: mesocycle, isMakingAPlan: true))
        case (.readyMade, .block(let onPicked)):
            router.showPrebuiltMesocycleDetailView(delegate: PrebuiltMesocycleDetailDelegate(
                mesocycle: mesocycle, isMakingAPlan: true, onAdded: handing(to: onPicked)
            ))
        case (.yours, .block(let onPicked)): handing(to: onPicked)(mesocycle)
        case (.yours, .program(let onMade)): await make(from: mesocycle, onMade: onMade)
        }
    }

    private func make(from mesocycle: Mesocycle, onMade: @MainActor (Macrocycle) -> Void) async {
        guard !isSaving else { return }
        isSaving = true
        defer { isSaving = false }
        do {
            let program = try await interactor.programOfBlock(mesocycle)
            interactor.playHaptic(option: .success)
            router.dismissEnvironment()
            onMade(program)
        } catch {
            interactor.trackEvent(event: Event.makeFail(error: error))
            interactor.playHaptic(option: .error)
            router.showAlert(title: String(localized: "Unable to Save Program"), error: error)
        }
    }

    // MARK: - Starting fresh

    func onNewBlockPressed() {
        guard case .block(let onPicked) = delegate.purpose else {
            return router.showCreateMesocycleView(delegate: CreateMesocycleDelegate(isPushed: true))
        }
        guard let userId = interactor.userId else {
            return router.showSimpleAlert(title: String(localized: "Unable to Create Block"), subtitle: String(localized: "Please try again."))
        }
        var design = MesocycleDesignDelegate.empty(authorId: userId)
        design.onMade = handing(to: onPicked)
        router.showMesocycleDesignView(delegate: design)
    }

    func onImportPressed() {
        guard case .program(let onMade) = delegate.purpose else { return }
        router.showImportProgramView(delegate: ImportProgramDelegate { [router] macrocycle in
            router.dismissEnvironment()
            onMade(macrocycle)
        })
    }

    private func handing(to onPicked: @escaping @MainActor (Mesocycle) -> Void) -> @MainActor (Mesocycle) -> Void {
        { [router] mesocycle in
            router.dismissEnvironment()
            onPicked(mesocycle)
        }
    }
}

extension NewProgramPresenter {
    enum Event: LoggableEvent {
        case onAppear(isAdding: Bool)
        case makeFail(error: Error)

        var eventName: String {
            switch self {
            case .onAppear: return "NewProgramView_Appear"
            case .makeFail: return "NewProgramView_Make_Fail"
            }
        }

        var parameters: [String: Any]? {
            switch self {
            case .onAppear(let isAdding): return ["is_adding": isAdding]
            case .makeFail(let error): return error.eventParameters
            }
        }

        var type: LogType {
            if case .makeFail = self { return .severe }
            return .analytic
        }
    }
}
