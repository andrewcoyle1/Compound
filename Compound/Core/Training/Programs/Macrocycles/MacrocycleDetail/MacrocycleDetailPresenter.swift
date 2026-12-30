//
//  MacrocycleDetailPresenter.swift
//  Compound
//
//  One macrocycle, new or saved: its name, its mesocycles in order, and where to start it. Starting
//  defaults to the first microcycle of the first mesocycle; someone joining part-way picks where
//  they are, and the microcycles before it count as done.
//

import SwiftUI

struct MacrocycleDetailDelegate {
    /// Nil for a new macrocycle.
    var macrocycle: Macrocycle?
}

@Observable
@MainActor
class MacrocycleDetailPresenter {
    private let interactor: MacrocycleDetailInteractor
    private let router: MacrocycleDetailRouter
    private let existing: Macrocycle?

    var name: String
    /// Mesocycle ids in order. A mesocycle may appear more than once.
    var mesocycleIds: [String]
    var startMesocycleIndex = 0 {
        didSet { startMicrocycleIndex = min(startMicrocycleIndex, max(startMicrocycleCount - 1, 0)) }
    }
    var startMicrocycleIndex = 0
    private(set) var isSaving = false

    init(interactor: MacrocycleDetailInteractor, router: MacrocycleDetailRouter, delegate: MacrocycleDetailDelegate) {
        self.interactor = interactor
        self.router = router
        self.existing = delegate.macrocycle
        self.name = delegate.macrocycle?.name ?? ""
        self.mesocycleIds = delegate.macrocycle?.mesocycleIds ?? []
    }

    var isNew: Bool { existing == nil }

    var title: String {
        isNew ? String(localized: "New Season") : name
    }

    /// The macrocycle being followed right now, so starting it again means starting over.
    var isFollowing: Bool {
        guard let existing else { return false }
        return interactor.currentMacrocycle?.id == existing.id && interactor.currentMacrocycle?.status == .active
    }

    var startButtonTitle: String {
        isFollowing ? String(localized: "Start Over") : String(localized: "Start Season")
    }

    var entries: [(index: Int, mesocycle: Mesocycle)] {
        mesocycleIds.enumerated().compactMap { index, id in
            interactor.mesocycles.first { $0.id == id }.map { (index, $0) }
        }
    }

    var library: [Mesocycle] {
        interactor.mesocycles.filter { !Mesocycle.isEasyRound($0.id) }.sorted { $0.name.localizedCaseInsensitiveCompare($1.name) == .orderedAscending }
    }

    var startMicrocycleCount: Int {
        let id = mesocycleIds.indices.contains(startMesocycleIndex) ? mesocycleIds[startMesocycleIndex] : nil
        return max(interactor.mesocycles.first { $0.id == id }?.numMicrocycles ?? 1, 1)
    }

    /// "3 blocks, 14 rounds"
    var summary: String {
        guard !entries.isEmpty else { return String(localized: "blocks, one after another") }
        let blocks = String(localized: "\(entries.count) blocks")
        let rounds = String(localized: "\(entries.map { max($0.mesocycle.numMicrocycles, 1) }.reduce(0, +)) rounds")
        return "\(blocks), \(rounds)"
    }

    /// "4 rounds, 3 workouts each"
    func detail(of mesocycle: Mesocycle) -> String {
        let rounds = String(localized: "\(mesocycle.numMicrocycles) rounds")
        let workouts = String(localized: "\(mesocycle.workoutTemplates.count { !$0.exercises.isEmpty }) workouts")
        return String(localized: "\(rounds), \(workouts) each")
    }

    var canSave: Bool {
        !trimmedName.isEmpty && !mesocycleIds.isEmpty && !isSaving
    }

    private var trimmedName: String {
        name.trimmingCharacters(in: .whitespaces)
    }

    func onViewAppear() {
        interactor.trackScreenEvent(event: Event.onAppear(isNew: isNew))
    }

    func onViewDisappear() {
        interactor.trackEvent(event: Event.onDisappear(isNew: isNew))
    }

    func onAddMesocyclePressed(_ mesocycle: Mesocycle) {
        mesocycleIds.append(mesocycle.id)
        if name.isEmpty { name = mesocycle.name }
        interactor.playHaptic(option: .selection)
    }

    /// One block to another place. The start stays on the block it was on.
    func onBlockMoved(from source: Int, to destination: Int) {
        guard source != destination, mesocycleIds.indices.contains(source), mesocycleIds.indices.contains(destination) else { return }
        var places = Array(mesocycleIds.indices)
        places.insert(places.remove(at: source), at: destination)
        let ids = mesocycleIds
        mesocycleIds = places.map { ids[$0] }
        let round = startMicrocycleIndex
        startMesocycleIndex = places.firstIndex(of: startMesocycleIndex) ?? 0
        startMicrocycleIndex = round
        interactor.playHaptic(option: .selection)
    }

    /// The start stays on its block, or goes to the one that takes its place.
    func onDeleteMesocycles(at offsets: IndexSet) {
        let before = offsets.count { $0 < startMesocycleIndex }
        if offsets.contains(startMesocycleIndex) { startMicrocycleIndex = 0 }
        let round = startMicrocycleIndex
        mesocycleIds.remove(atOffsets: offsets)
        startMesocycleIndex = min(startMesocycleIndex - before, max(mesocycleIds.count - 1, 0))
        startMicrocycleIndex = min(round, startMicrocycleCount - 1)
    }

    func onSavePressed() {
        guard canSave else { return }
        run(start: Event.saveStart, success: Event.saveSuccess, failure: Event.saveFail) { [self] in
            try await interactor.saveMacrocycle(edited())
        }
    }

    /// Asks first when it would replace the macrocycle being followed, or restart this one.
    func onStartPressed() {
        guard canSave else { return }
        guard let current = interactor.currentMacrocycle, current.status == .active else {
            start()
            return
        }
        let confirmTitle = startButtonTitle
        router.showAlert(
            title: isFollowing ? String(localized: "Restart \(current.name)?") : String(localized: "Replace \(current.name)?"),
            subtitle: String(localized: "Progress in the season you're following stops counting. Your workout history is kept."),
            buttons: {
                AnyView(
                    Group {
                        Button(confirmTitle, role: .destructive) { self.start() }
                        Button("Cancel", role: .cancel) { }
                    }
                )
            }
        )
    }

    func onDeletePressed() {
        guard let existing else { return }
        router.showAlert(
            title: String(localized: "Delete \(existing.name)?"),
            subtitle: String(localized: "The blocks in it are kept. This can't be undone."),
            buttons: {
                AnyView(
                    Group {
                        Button("Delete", role: .destructive) {
                            self.run(start: Event.deleteStart, success: Event.deleteSuccess, failure: Event.deleteFail) { [self] in
                                try await interactor.deleteMacrocycle(existing)
                            }
                        }
                        Button("Cancel", role: .cancel) { }
                    }
                )
            }
        )
    }

    private func start() {
        let macrocycle = edited()
        let mesocycleIndex = startMesocycleIndex
        let microcycleIndex = startMicrocycleIndex
        interactor.trackEvent(event: Event.start(mesocycleIndex: mesocycleIndex, microcycleIndex: microcycleIndex))
        run(start: nil, success: Event.startSuccess, failure: Event.startFail) { [self] in
            try await interactor.startMacrocycle(macrocycle, atMesocycle: mesocycleIndex, microcycle: microcycleIndex)
        }
    }

    /// Runs a write, then leaves; on failure stays, with an alert. `start` is nil for starting the
    /// macrocycle, whose `MacrocycleDetailView_Start` (with the start point) is logged by `start()`.
    private func run(start: Event?, success: Event, failure: @escaping (Error) -> Event, _ write: @escaping () async throws -> Void) {
        if let start { interactor.trackEvent(event: start) }
        isSaving = true
        Task {
            defer { isSaving = false }
            do {
                try await write()
                interactor.trackEvent(event: success)
                interactor.playHaptic(option: .success)
                router.dismissScreen()
            } catch {
                interactor.trackEvent(event: failure(error))
                interactor.playHaptic(option: .error)
                router.showAlert(error: error)
            }
        }
    }

    private func edited() -> Macrocycle {
        var macrocycle = existing ?? Macrocycle(
            authorId: interactor.userId ?? "",
            name: trimmedName,
            mesocycleIds: mesocycleIds,
            status: .notStarted
        )
        macrocycle.name = trimmedName
        macrocycle.mesocycleIds = mesocycleIds
        return macrocycle
    }
}

extension MacrocycleDetailPresenter {
    enum Event: LoggableEvent {
        case onAppear(isNew: Bool)
        case onDisappear(isNew: Bool)
        case start(mesocycleIndex: Int, microcycleIndex: Int)
        case startSuccess
        case startFail(error: Error)
        case saveStart
        case saveSuccess
        case saveFail(error: Error)
        case deleteStart
        case deleteSuccess
        case deleteFail(error: Error)

        var eventName: String {
            switch self {
            case .onAppear:      return "MacrocycleDetailView_Appear"
            case .onDisappear:   return "MacrocycleDetailView_Disappear"
            case .start:         return "MacrocycleDetailView_Start"
            case .startSuccess:  return "MacrocycleDetailView_Start_Success"
            case .startFail:     return "MacrocycleDetailView_Start_Fail"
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
            case .onAppear(let isNew), .onDisappear(let isNew):
                return ["is_new": isNew]
            case .start(let mesocycleIndex, let microcycleIndex):
                return ["start_mesocycle_index": mesocycleIndex, "start_microcycle_index": microcycleIndex]
            case .startFail(let error), .saveFail(let error), .deleteFail(let error):
                return error.eventParameters
            default:
                return nil
            }
        }

        var type: LogType {
            switch self {
            case .startFail, .saveFail, .deleteFail: return .severe
            default:                                 return .analytic
            }
        }
    }
}
