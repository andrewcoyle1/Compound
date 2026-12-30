//
//  VisitGymPresenter.swift
//  Compound
//

import SwiftUI

@MainActor
protocol VisitGymInteractor: GlobalInteractor {
    var userId: String? { get }
    var currentUser: UserModel? { get }
    var allExercises: [ExerciseModel] { get }
    var workoutSessions: [WorkoutSessionModel] { get }
    func startVisit(_ gym: GymProfileModel, standIns: [StandIn], isForgotten: Bool) async throws
}

extension CoreInteractor: VisitGymInteractor { }

struct VisitGymDelegate {
    let template: WorkoutTemplateModel
    let mesocycleId: String?
}

/// A gym visited once: tap what is there, and the workout changes to fit.
@Observable
@MainActor
final class VisitGymPresenter {
    var name = ""
    var isForgotten = true
    private(set) var kit: Set<VisitKit> = [.dumbbells, .bench]
    private(set) var isSaving = false
    private(set) var standIns: [StandIn] = []
    /// Exercises nothing there can do.
    private(set) var without = 0

    private let interactor: VisitGymInteractor
    private let router: GlobalRouter
    private let delegate: VisitGymDelegate
    private let blank: GymProfileModel

    init(interactor: VisitGymInteractor, router: GlobalRouter, delegate: VisitGymDelegate) {
        self.interactor = interactor
        self.router = router
        self.delegate = delegate
        blank = GymProfileModel(authorId: interactor.userId ?? "", name: "")
            .adaptingDefaults(to: interactor.currentUser?.submittedWeightUnitPreference == .pounds ? .pounds : .kilograms)
        fit()
    }

    var workoutName: String { delegate.template.name }
    var exerciseCount: Int { delegate.template.exercises.count }

    var gym: GymProfileModel {
        var gym = blank.having(kit)
        let typed = name.trimmingCharacters(in: .whitespacesAndNewlines)
        gym.name = typed.isEmpty ? String(localized: "Another Gym") : typed
        return gym
    }

    /// What takes each exercise's place there.
    private func fit() {
        let gym = gym
        let library = interactor.allExercises.filter(gym.canDo)
        var inWorkout = Set(delegate.template.exercises.map(\.exercise.id))
        var found: [StandIn] = []
        without = 0
        for slot in delegate.template.exercises where !gym.canDo(slot.exercise) {
            let choice = PlanSwap.choices(
                for: slot.exercise, planned: slot.substituteExerciseIds, inWorkout: inWorkout, library: library, sessions: interactor.workoutSessions
            ).first { !$0.isInWorkout }
            guard let choice else {
                without += 1
                continue
            }
            inWorkout.insert(choice.exercise.id)
            found.append(StandIn(
                exerciseId: slot.exercise.id, replacementId: choice.exercise.id, planId: delegate.mesocycleId, slotId: slot.id, gymId: gym.id,
                // A gym that is forgotten takes these with it.
                until: Date().addingTimeInterval(Double(VisitedGyms.daysKept) * 86_400)
            ))
        }
        standIns = found
    }

    func onViewAppear() { interactor.trackScreenEvent(event: Event.onAppear) }

    func onKitPressed(_ item: VisitKit) {
        if kit.remove(item) == nil { kit.insert(item) }
        interactor.playHaptic(option: .selection)
        fit()
    }

    func onTrainPressed() async {
        guard !isSaving else { return }
        isSaving = true
        defer { isSaving = false }
        do {
            try await interactor.startVisit(gym, standIns: isForgotten ? standIns : standIns.map(Self.lasting), isForgotten: isForgotten)
            interactor.trackEvent(event: Event.started(swaps: standIns.count))
            interactor.playHaptic(option: .success)
            router.dismissScreen()
        } catch {
            interactor.trackEvent(event: Event.fail(error))
            interactor.playHaptic(option: .error)
            router.showAlert(title: String(localized: "Unable to Save This Gym"), error: error)
        }
    }

    /// For a gym that is kept, inside its plan. Without a plan there is nothing to tell it from a repair.
    private static func lasting(_ standIn: StandIn) -> StandIn {
        guard standIn.planId != nil else { return standIn }
        var standIn = standIn
        standIn.until = nil
        return standIn
    }

    enum Event: LoggableEvent {
        case onAppear
        case started(swaps: Int)
        case fail(Error)

        var eventName: String {
            switch self {
            case .onAppear: return "VisitGymView_Appear"
            case .started: return "VisitGymView_Started"
            case .fail: return "VisitGymView_Fail"
            }
        }

        var parameters: [String: Any]? {
            switch self {
            case .onAppear: return nil
            case .started(let swaps): return ["swaps": swaps]
            case .fail(let error): return error.eventParameters
            }
        }

        var type: LogType {
            if case .fail = self { return .severe }
            return .analytic
        }
    }
}
