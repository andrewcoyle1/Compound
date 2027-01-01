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
    
    var activeMesocycle: Mesocycle? {
        interactor.activeMesocycle
    }
    
    var nonActiveMesocycles: [Mesocycle] {
        savedMesocycles.filter { $0.id != activeMesocycle?.id }
    }
    
    /// An easy round belongs to the block it came after, so it is not a plan to pick.
    var savedMesocycles: [Mesocycle] {
        interactor.mesocycles.filter { !Mesocycle.isEasyRound($0.id) }
    }

    var prebuiltMesocycles: [Mesocycle] {
        interactor.prebuiltMesocycles
    }
    
    init(
        interactor: MesocycleLibraryInteractor,
        router: MesocycleLibraryRouter,
        delegate: MesocycleLibraryDelegate = MesocycleLibraryDelegate()
    ) {
        self.interactor = interactor
        self.router = router
        self.delegate = delegate
    }
    
    /// The `onAppear`/`onDisappear` cases were declared here from the start but the screen had no
    /// hooks to send them, so the mesocycle library was the one screen missing from screen views.
    func onViewAppear() {
        interactor.trackScreenEvent(event: Event.onAppear)
    }

    func onViewDisappear() {
        interactor.trackEvent(event: Event.onDisappear)
    }

    func showDeleteAlert(mesocycle: Mesocycle) {
        router.showAlert(
            title: String(localized: "Delete Mesocycle"),
            subtitle: mesocycle.id == activeMesocycle?.id
                ? String(localized: "Are you sure you want to delete your active mesocycle '\(mesocycle.name)'? This will remove all scheduled workouts and you'll need to create or select a new mesocycle.")
                : String(localized: "Delete '\(mesocycle.name)'? This can't be undone."),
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

    func onSavedMesocyclePressed(_ mesocycle: Mesocycle) {
        router.showEditMesocycleView(delegate: EditMesocycleDelegate(mesocycle: mesocycle))
    }
    
    func deleteMesocycle(_ mesocycle: Mesocycle) async {
        interactor.trackEvent(event: Event.deleteMesocycleStart)
        do {
            try await interactor.deleteMesocycle(mesocycleId: mesocycle.id)
            interactor.trackEvent(event: Event.deleteMesocycleSuccess)
        } catch {
            interactor.trackEvent(event: Event.deleteMesocycleFail(error: error))
            // The mesocycle is still listed after a failed delete, so say so rather than leave the
            // confirmation looking like it did nothing.
            router.showSimpleAlert(title: String(localized: "Unable to Delete Mesocycle"), subtitle: String(localized: "Please try again."))
        }
    }
        
    func onPrebuiltMesocyclePressed(_ mesocycle: Mesocycle) {
        router.showPrebuiltMesocycleDetailView(
            delegate: PrebuiltMesocycleDetailDelegate(mesocycle: mesocycle, leavesLibrary: delegate.isPicking)
        )
    }

    func onImportProgramPressed() {
        router.showImportProgramView()
    }

    func onCreateMesocyclePressed() {
        router.showCreateMesocycleView(delegate: CreateMesocycleDelegate())
    }

    func onSharePressed(_ mesocycle: Mesocycle) {
        router.showShareToFollowerView(delegate: ShareToFollowerDelegate(payload: .mesocycle(mesocycle)))
    }

    func onSeasonPressed(_ macrocycle: Macrocycle) {
        router.showMacrocycleDetailView(delegate: MacrocycleDetailDelegate(macrocycle: macrocycle))
    }

    func onAllSeasonsPressed() {
        router.showMacrocyclesView()
    }

    func onFinishedPressed() {
        router.showFinishedBlocksView()
    }
}

// MARK: - The plan being followed

extension MesocycleLibraryPresenter {
    /// The workouts done of all the block has, rest days aside. A skipped one is neither done nor left.
    struct Following: Equatable {
        let name: String
        let done: Int
        let total: Int
        let left: Int

        var fraction: Double { total == 0 ? 0 : Double(done) / Double(total) }
    }

    /// A block of the season, as wide as its rounds.
    struct SeasonBlock: Identifiable, Equatable {
        /// Its place in the season: the same block can come twice.
        let id: Int
        let name: String
        let rounds: Int
        let fraction: Double
        let isCurrent: Bool
    }

    var following: Following? {
        guard let run = interactor.activeMesocycleRun else { return nil }
        let slots = MesocycleSchedule.progress(of: run, sessions: interactor.workoutSessions).cycles.joined().filter { !$0.isRest }
        return Following(
            name: run.mesocycle.name,
            done: slots.count { $0.completedSessionId != nil },
            total: slots.count,
            left: slots.count { $0.isOpenWorkout }
        )
    }

    /// The season the plan is part of.
    var season: Macrocycle? { interactor.currentMacrocycle }

    func blocks(of macrocycle: Macrocycle) -> [SeasonBlock] {
        let library = Dictionary(interactor.mesocycles.map { ($0.id, $0) }, uniquingKeysWith: { first, _ in first })
        return macrocycle.mesocycleIds.enumerated().compactMap { index, id in
            guard let mesocycle = library[id] else { return nil }
            let isCurrent = index == macrocycle.mesocycleIndex
            return SeasonBlock(
                id: index,
                name: mesocycle.name,
                rounds: max(mesocycle.numMicrocycles, 1),
                fraction: isCurrent ? following?.fraction ?? 0 : index < macrocycle.mesocycleIndex ? 1 : 0,
                isCurrent: isCurrent
            )
        }
    }

    var hasFinishedBlocks: Bool { !interactor.finishedBlocks.isEmpty }

    /// "3 workouts"
    func workouts(of mesocycle: Mesocycle) -> String {
        String(localized: "\(mesocycle.workoutTemplates.count { !$0.exercises.isEmpty }) workouts")
    }

    /// "4 rounds, done in Nov"
    func rounds(of mesocycle: Mesocycle) -> String {
        let rounds = String(localized: "\(mesocycle.numMicrocycles) rounds")
        guard let ended = interactor.finishedBlocks.filter({ $0.mesocycleId == mesocycle.id }).map(\.endedAt).max() else { return rounds }
        return String(localized: "\(rounds), done in \(ended.formatted(.dateTime.month(.abbreviated)))")
    }

    func pictures(of mesocycle: Mesocycle) -> [ExercisePicture] {
        // One from each workout, so that a plan's drawings say more than its first day.
        ExercisePicture.few(of: mesocycle.workoutTemplates.compactMap(\.exercises.first).map(\.exercise))
    }
}

extension MesocycleLibraryPresenter {
    enum Event: LoggableEvent {
        case onAppear
        case onDisappear
        case deleteMesocycleStart
        case deleteMesocycleSuccess
        case deleteMesocycleFail(error: Error)

        var eventName: String {
            switch self {
            case .onAppear:             return "TrainingProgramLibraryView_Appear"
            case .onDisappear:          return "TrainingProgramLibraryView_Disappear"
            case .deleteMesocycleStart:   return "TrainingProgramLibraryView_DeleteProgram_Start"
            case .deleteMesocycleSuccess: return "TrainingProgramLibraryView_DeleteProgram_Success"
            case .deleteMesocycleFail:    return "TrainingProgramLibraryView_DeleteProgram_Fail"
            }
        }
        
        var parameters: [String: Any]? {
            switch self {
            case .deleteMesocycleFail(error: let error):
                return error.eventParameters
            default:
                return nil
            }
        }
        
        var type: LogType {
            switch self {
            case .deleteMesocycleFail:
                return .severe
            default:
                return .analytic
            }
        }
    }
}
