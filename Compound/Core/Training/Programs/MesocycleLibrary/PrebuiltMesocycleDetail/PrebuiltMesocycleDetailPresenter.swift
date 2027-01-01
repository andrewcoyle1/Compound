//
//  PrebuiltMesocycleDetailPresenter.swift
//  Compound
//
//  Created by Andrew Coyle on 25/09/2026.
//

import SwiftUI

@Observable
@MainActor
class PrebuiltMesocycleDetailPresenter {

    private let interactor: PrebuiltMesocycleDetailInteractor
    private let router: PrebuiltMesocycleDetailRouter

    private let delegate: PrebuiltMesocycleDetailDelegate
    private(set) var isStarting = false

    var mesocycle: Mesocycle { delegate.mesocycle }

    init(interactor: PrebuiltMesocycleDetailInteractor, router: PrebuiltMesocycleDetailRouter, delegate: PrebuiltMesocycleDetailDelegate) {
        self.interactor = interactor
        self.router = router
        self.delegate = delegate
    }

    // MARK: - What it comes to

    var setsARound: Int { mesocycle.workoutTemplates.reduce(0) { $0 + $1.asTrained(inRound: 1).plannedSets } }

    /// "sets a round, 8 rounds"
    var unitText: String {
        let rounds = String(localized: "\(mesocycle.numMicrocycles) rounds")
        return String(localized: "sets a round, \(rounds)")
    }

    /// "sets, ~50 min"
    func unit(_ day: WorkoutTemplateModel) -> String {
        let minutes = PlanMinutes.text(of: day.asTrained(inRound: 1), saved: nil, history: [])
        return String(localized: "sets, \(minutes)")
    }

    func sets(_ day: WorkoutTemplateModel) -> String { day.asTrained(inRound: 1).plannedSets.formatted() }

    /// How it changes over its rounds: "The sets go up, and the last round is easier."
    var courseText: String? {
        let isRising = mesocycle.workoutTemplates.contains { $0.exercises.contains { !$0.setTargetsByMicrocycle.isEmpty } }
        switch (mesocycle.deload, isRising) {
        case (.none, false): return nil
        case (.none, true): return String(localized: "The sets change as the rounds go by.")
        case (.start, _): return String(localized: "The first round is easier.")
        case (.end, false): return String(localized: "The last round is easier.")
        case (.end, true): return String(localized: "The sets change as the rounds go by, and the last round is easier.")
        }
    }

    // MARK: - Changing it

    /// Opens a copy of the user's own, which is saved only if they save it.
    func onChangePressed() {
        guard !isStarting, let userId = interactor.userId else { return }
        interactor.trackEvent(event: Event.change(mesocycleId: mesocycle.id))
        let copy = MesocycleManager.copy(of: mesocycle, authorId: userId)
        let design = MesocycleDesignDelegate(plan: copy, onComplete: delegate.onStarted, onMade: delegate.onAdded)
        if delegate.isMakingAPlan { router.showMesocycleDesignView(delegate: design) } else { router.showNewMesocycleView(delegate: design) }
    }

    // MARK: - Starting it

    func onViewAppear() {
        interactor.trackScreenEvent(event: Event.onAppear(mesocycleId: mesocycle.id))
    }

    func onViewDisappear() {
        interactor.trackEvent(event: Event.onDisappear(mesocycleId: mesocycle.id))
    }

    var isAdding: Bool { delegate.onAdded != nil }

    /// Keeps a copy for the program it is picked for. Nothing starts.
    func onAddPressed() async {
        guard !isStarting, let onAdded = delegate.onAdded else { return }
        isStarting = true
        defer { isStarting = false }
        do {
            let copy = try await interactor.keepCopy(of: mesocycle)
            interactor.playHaptic(option: .success)
            onAdded(copy)
        } catch {
            interactor.trackEvent(event: Event.startFail(mesocycleId: mesocycle.id, error: error))
            interactor.playHaptic(option: .error)
            router.showAlert(title: String(localized: "Unable to Save Block"), error: error)
        }
    }

    /// Copies the template under the user and makes the copy active, then returns to the library,
    /// where it now shows as the active mesocycle, or to whoever opened the library to pick one.
    func onStartPressed() async {
        guard !isStarting else { return }
        isStarting = true
        defer { isStarting = false }
        interactor.trackEvent(event: Event.startStart(mesocycleId: mesocycle.id))
        do {
            _ = try await interactor.startPrebuiltMesocycle(mesocycle)
            interactor.trackEvent(event: Event.startSuccess(mesocycleId: mesocycle.id))
            interactor.playHaptic(option: .success)
            if let onStarted = delegate.onStarted {
                onStarted()
            } else if delegate.isMakingAPlan {
                router.dismissEnvironment()
            } else if delegate.leavesLibrary {
                router.dismissPushStack()
            } else {
                router.dismissScreen()
            }
        } catch {
            interactor.trackEvent(event: Event.startFail(mesocycleId: mesocycle.id, error: error))
            interactor.playHaptic(option: .error)
            router.showAlert(title: String(localized: "Unable to Start Program"), error: error)
        }
    }
}

extension PrebuiltMesocycleDetailPresenter {
    enum Event: LoggableEvent {
        case onAppear(mesocycleId: String)
        case onDisappear(mesocycleId: String)
        case change(mesocycleId: String)
        case startStart(mesocycleId: String)
        case startSuccess(mesocycleId: String)
        case startFail(mesocycleId: String, error: Error)

        var eventName: String {
            switch self {
            case .onAppear:     return "PrebuiltProgramDetailView_Appear"
            case .onDisappear:  return "PrebuiltProgramDetailView_Disappear"
            case .change:       return "PrebuiltProgramDetailView_Change"
            case .startStart:   return "PrebuiltProgramDetailView_Start_Start"
            case .startSuccess: return "PrebuiltProgramDetailView_Start_Success"
            case .startFail:    return "PrebuiltProgramDetailView_Start_Fail"
            }
        }

        var parameters: [String: Any]? {
            switch self {
            case .onAppear(let mesocycleId), .onDisappear(let mesocycleId), .change(let mesocycleId),
                 .startStart(let mesocycleId), .startSuccess(let mesocycleId):
                return ["program_id": mesocycleId]
            case .startFail(let mesocycleId, let error):
                var params = error.eventParameters
                params["program_id"] = mesocycleId
                return params
            }
        }

        var type: LogType {
            switch self {
            case .startFail: return .severe
            default:         return .analytic
            }
        }
    }
}
