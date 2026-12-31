//
//  PlanSwapPresenter.swift
//  Compound
//

import SwiftUI

@Observable
@MainActor
final class PlanSwapPresenter {

    private let interactor: PlanEditorInteractor
    private let router: PlanEditorRouter
    private let editor: PlanEditor
    private let dayId: String
    private let slotId: String

    private(set) var choices: [PlanSwapChoice] = []
    private(set) var pickedId: String?
    /// How long it is swapped for.
    enum Lasting: Hashable, CaseIterable { case forGood, oneRound }
    var lasting: Lasting = .forGood

    init(interactor: PlanEditorInteractor, router: PlanEditorRouter, delegate: PlanExerciseDelegate) {
        self.interactor = interactor
        self.router = router
        self.editor = delegate.editor
        self.dayId = delegate.dayId
        self.slotId = delegate.slotId
        if let day, let exercise {
            choices = PlanSwap.choices(for: exercise, in: day, library: interactor.allExercises, sessions: interactor.workoutSessions)
            pickedId = choices.first { !$0.isInWorkout }?.id
        }
    }

    func onViewAppear() { interactor.trackScreenEvent(event: Event.onAppear) }

    var day: WorkoutTemplateModel? { editor.day(dayId) }
    var exercise: WorkoutTemplateExercise? { day?.exercises.first { $0.id == slotId } }
    var picked: PlanSwapChoice? { choices.first { $0.id == pickedId } }

    var targets: String {
        exercise.map { PlanTargets.text($0.setTargets(forMicrocycle: editor.round(of: dayId))) } ?? ""
    }

    var round: Int { editor.round(of: dayId) }

    /// One round of a plan being followed can differ. The swap is for the saved exercise, so one changed
    /// here and not saved has nothing to go back to.
    var offersOneRound: Bool {
        editor.isActive && !editor.isNew && editor.savedDay(dayId)?.exercises.first { $0.id == slotId }?.exercise.id == exercise?.exercise.id
    }

    func title(_ lasting: Lasting) -> String {
        lasting == .forGood ? String(localized: "From Now On") : String(localized: "Only Round \(round)")
    }

    func onPicked(_ choice: PlanSwapChoice) {
        pickedId = choice.id
        interactor.playHaptic(option: .selection)
    }

    /// "Lats stay at 12 sets a round"
    var effect: String? {
        guard let picked else { return nil }
        let days = editor.plan.workoutTemplates.map(editor.next)
        guard let sets = PlanSwap.muscleSets(in: days, slotId: slotId, to: picked.exercise) else { return nil }
        let before = sets.before.formatted(.number.precision(.fractionLength(0...1)))
        let after = sets.after.formatted(.number.precision(.fractionLength(0...1)))
        return sets.before == sets.after
            ? String(localized: "\(sets.muscle.name): still \(after) sets a round")
            : String(localized: "\(sets.muscle.name): \(before) to \(after) sets a round")
    }

    func onSwapPressed() {
        guard let picked else { return }
        if lasting == .oneRound, offersOneRound {
            standIn(picked.exercise)
        } else {
            swap(to: picked.exercise)
        }
        router.dismissScreen()
    }

    /// It holds straight away: the plan itself doesn't change, so there is nothing to save.
    private func standIn(_ replacement: ExerciseModel) {
        guard let exercise else { return }
        interactor.trackEvent(event: Event.swappedForARound)
        interactor.keepStandIns([
            StandIn(exerciseId: exercise.exercise.id, replacementId: replacement.id, planId: editor.plan.id, slotId: slotId, round: round)
        ])
        interactor.playHaptic(option: .success)
    }

    /// Any exercise in the library. It joins the choices, picked, so its effect is read before it goes in.
    func onAnotherPressed() {
        router.showSwapExercisePickerView(delegate: SwapExerciseDelegate(alternativeIds: exercise?.substituteExerciseIds ?? [])) { [weak self] exercise in
            self?.onFound(exercise)
        }
    }

    func onFound(_ found: ExerciseModel) {
        guard found.id != exercise?.exercise.id else { return }
        if !choices.contains(where: { $0.id == found.id }) {
            let isInWorkout = day?.exercises.contains { $0.exercise.id == found.id } == true
            let times = interactor.workoutSessions.filter { $0.isFinishedWorkout && $0.exercises.contains { $0.templateId == found.id } }.count
            choices.insert(PlanSwapChoice(exercise: found, isInWorkout: isInWorkout, timesDone: times), at: 0)
        }
        pickedId = found.id
    }

    private func swap(to exercise: ExerciseModel) {
        interactor.trackEvent(event: Event.swapped)
        editor.edit(exercise: slotId, in: dayId) { $0 = PlanSwap.swapping($0, to: exercise) }
        interactor.playHaptic(option: .success)
    }
}

extension PlanSwapPresenter {
    enum Event: LoggableEvent {
        case onAppear
        case swapped
        case swappedForARound

        var eventName: String {
            switch self {
            case .onAppear: return "PlanSwapView_Appear"
            case .swapped: return "PlanSwapView_Swapped"
            case .swappedForARound: return "PlanSwapView_SwappedForARound"
            }
        }

        var parameters: [String: Any]? { nil }
        var type: LogType { .analytic }
    }
}
