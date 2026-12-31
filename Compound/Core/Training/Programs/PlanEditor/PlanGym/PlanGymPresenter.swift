//
//  PlanGymPresenter.swift
//  Compound
//

import SwiftUI

/// One workout of a plan at one gym.
struct PlanGymDelegate {
    let editor: PlanEditor
    let dayId: String
    let gym: GymProfileModel
}

/// How a gym does with a workout, for the row that opens this page.
struct PlanGymNote: Identifiable {
    let gym: GymProfileModel
    /// Exercises it hasn't the equipment for.
    let missing: Int
    /// How many of them have another in their place there.
    let swapped: Int

    var id: String { gym.id }
    var title: String {
        swapped == missing
            ? String(localized: "\(swapped) are swapped at \(gym.name)")
            : String(localized: "\(gym.name) can’t do \(missing) of these")
    }

    /// Gyms with something missing, the usual one first.
    static func notes(for day: WorkoutTemplateModel, planId: String, gyms: [GymProfileModel], usualId: String?, standIns: [StandIn]) -> [PlanGymNote] {
        gyms.compactMap { gym -> PlanGymNote? in
            let missing = day.exercises.filter { !gym.canDo($0.exercise) }
            guard !missing.isEmpty else { return nil }
            let place = TrainingPlace(planId: planId, gymId: gym.id)
            let swapped = missing.filter { StandIns.standIn(for: $0.exercise.id, slotId: $0.id, in: standIns, at: place) != nil }
            return PlanGymNote(gym: gym, missing: missing.count, swapped: swapped.count)
        }
        .sorted { ($0.gym.id == usualId ? 0 : 1, $0.gym.name) < ($1.gym.id == usualId ? 0 : 1, $1.gym.name) }
    }
}

@Observable
@MainActor
final class PlanGymPresenter {

    private let interactor: PlanEditorInteractor
    private let router: PlanEditorRouter
    private let editor: PlanEditor
    private let dayId: String
    let gym: GymProfileModel

    /// By place in the workout: what takes the exercise's place at this gym.
    private(set) var picked: [String: ExerciseModel] = [:]

    init(interactor: PlanEditorInteractor, router: PlanEditorRouter, delegate: PlanGymDelegate) {
        self.interactor = interactor
        self.router = router
        editor = delegate.editor
        dayId = delegate.dayId
        gym = delegate.gym
        let place = TrainingPlace(planId: editor.plan.id, gymId: gym.id)
        for slot in exercises where !canDo(slot) {
            let kept = StandIns.standIn(for: slot.exercise.id, slotId: slot.id, in: interactor.standIns, at: place)
            picked[slot.id] = kept.flatMap { kept in interactor.allExercises.first { $0.id == kept.replacementId } }
                ?? choices(for: slot).first?.exercise
        }
    }

    func onViewAppear() { interactor.trackScreenEvent(event: Event.onAppear) }

    var dayName: String { editor.day(dayId)?.name ?? "" }
    var exercises: [WorkoutTemplateExercise] { editor.day(dayId)?.exercises ?? [] }

    func canDo(_ slot: WorkoutTemplateExercise) -> Bool { gym.canDo(slot.exercise) }

    var title: String { String(localized: "\(gym.name) can’t do \(exercises.filter { !canDo($0) }.count) of these") }

    /// What this gym can do in its place, without what the workout already has.
    func choices(for slot: WorkoutTemplateExercise) -> [PlanSwapChoice] {
        let library = interactor.allExercises.filter(gym.canDo)
        let inWorkout = Set(exercises.map(\.exercise.id)).union(picked.filter { $0.key != slot.id }.values.map(\.id))
        return PlanSwap.choices(
            for: slot.exercise, planned: slot.substituteExerciseIds, inWorkout: inWorkout, library: library, sessions: interactor.workoutSessions
        ).filter { !$0.isInWorkout }
    }

    func targets(_ slot: WorkoutTemplateExercise) -> String {
        PlanTargets.text(slot.setTargets(forMicrocycle: editor.round(of: dayId)))
    }

    func detail(_ slot: WorkoutTemplateExercise) -> String {
        if canDo(slot) { return String(localized: "fine here") }
        return picked[slot.id] == nil ? String(localized: "nothing here does its job") : String(localized: "for \(slot.exercise.name)")
    }

    func onPicked(_ exercise: ExerciseModel, for slot: WorkoutTemplateExercise) {
        picked[slot.id] = exercise
        interactor.playHaptic(option: .selection)
    }

    func onAnotherPressed(for slot: WorkoutTemplateExercise) {
        router.showSwapExercisePickerView(delegate: SwapExerciseDelegate(alternativeIds: slot.substituteExerciseIds)) { [weak self] in
            self?.onPicked($0, for: slot)
        }
    }

    // MARK: - Keeping them

    private var kept: [StandIn] {
        let slots = Set(exercises.map(\.id))
        return interactor.standIns.filter { $0.gymId == gym.id && $0.planId == editor.plan.id && $0.slotId.map(slots.contains) == true }
    }

    var hasKept: Bool { !kept.isEmpty }

    func onUsePressed() {
        let new = exercises.compactMap { slot -> StandIn? in
            guard !canDo(slot), let exercise = picked[slot.id] else { return nil }
            return StandIn(exerciseId: slot.exercise.id, replacementId: exercise.id, planId: editor.plan.id, slotId: slot.id, gymId: gym.id)
        }
        interactor.keepStandIns(new)
        interactor.trackEvent(event: Event.kept(count: new.count))
        interactor.playHaptic(option: .success)
        router.dismissScreen()
    }

    func onStopPressed() {
        interactor.dropStandIns(kept.map(\.id))
        interactor.playHaptic(option: .selection)
        router.dismissScreen()
    }
}

extension PlanGymPresenter {
    enum Event: LoggableEvent {
        case onAppear
        case kept(count: Int)

        var eventName: String {
            switch self {
            case .onAppear: return "PlanGymView_Appear"
            case .kept: return "PlanGymView_Kept"
            }
        }

        var parameters: [String: Any]? {
            if case .kept(let count) = self { return ["swap_count": count] }
            return nil
        }

        var type: LogType { .analytic }
    }
}
