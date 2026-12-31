//
//  PlanExercisePresenter.swift
//  Compound
//

import SwiftUI

@Observable
@MainActor
final class PlanExercisePresenter {

    private let interactor: PlanEditorInteractor
    private let router: PlanEditorRouter

    let editor: PlanEditor
    let dayId: String
    let slotId: String

    /// How long the change lasts. It belongs to this exercise alone.
    private(set) var scope: PlanScope
    /// What the rounds the change doesn't reach go by.
    private var base: WorkoutTemplateExercise?
    private var hasOpenedRounds = false

    init(interactor: PlanEditorInteractor, router: PlanEditorRouter, delegate: PlanExerciseDelegate) {
        self.interactor = interactor
        self.router = router
        self.editor = delegate.editor
        self.dayId = delegate.dayId
        self.slotId = delegate.slotId
        self.scope = .fromNowOn
        self.base = nil
        findBase()
    }

    func onViewAppear() {
        interactor.trackScreenEvent(event: Event.onAppear)
        guard hasOpenedRounds else { return }
        // They may have changed there, so what the other rounds go by has too.
        hasOpenedRounds = false
        findBase()
    }
    func onViewDisappear() { interactor.trackEvent(event: Event.onDisappear) }

    /// The saved exercise, when what is here can be made from it by one change to its targets: then
    /// "Only Round 3" can still give the other rounds back what they had. Otherwise the exercise as it is.
    private func findBase() {
        base = exercise
        guard let exercise, let saved = savedExercise, saved.exercise.id == exercise.exercise.id else { return }
        let round = round
        for scope in [PlanScope.fromNowOn, .onlyThisRound] {
            let made = PlanTargets.setting(targets, on: saved, round: round, scope: scope, rounds: editor.rounds)
            guard hasSameTargets(made, exercise) else { continue }
            base = saved
            self.scope = scope
            return
        }
    }

    private func hasSameTargets(_ first: WorkoutTemplateExercise, _ second: WorkoutTemplateExercise) -> Bool {
        (1...editor.rounds).allSatisfy {
            PlanTargets.isSame(first.setTargets(forMicrocycle: $0), second.setTargets(forMicrocycle: $0))
        }
    }

    // MARK: - The exercise

    var day: WorkoutTemplateModel? { editor.day(dayId) }

    /// It is gone when adding it was taken back from the list of changes.
    var exercise: WorkoutTemplateExercise? { day?.exercises.first { $0.id == slotId } }

    private var savedExercise: WorkoutTemplateExercise? { editor.savedDay(dayId)?.exercises.first { $0.id == slotId } }

    var round: Int { editor.round(of: dayId) }

    var targets: [SetTarget] { exercise?.setTargets(forMicrocycle: round) ?? [] }

    var sets: Int { targets.count }

    /// Nil when the sets ask for different reps, or none.
    var reps: ClosedRange<Int>? { PlanTargets.reps(targets) }

    var repsLeft: Int? { PlanTargets.repsLeft(targets) }

    /// A plank or a run has no reps to aim for.
    var countsReps: Bool {
        guard let metrics = exercise?.exercise.trackableMetrics, !metrics.isEmpty else { return true }
        return metrics.contains(.reps) || metrics.contains(.repsPerSide)
    }

    var repBounds: ClosedRange<Int> {
        1...max(20, min(((reps?.upperBound ?? 0) + 9) / 10 * 10, PlanTargets.mostReps))
    }

    // MARK: - Changing it

    func onSetsPressed(_ step: Int) {
        guard canStepSets(step) else { return }
        set(PlanTargets.withSets(sets + step, targets))
        interactor.playHaptic(option: .selection)
    }

    func canStepSets(_ step: Int) -> Bool { (1...max(PlanTargets.mostSets, sets)).contains(sets + step) }

    func onRepsChanged(_ reps: ClosedRange<Int>) { set(PlanTargets.withReps(reps, targets)) }

    func onRepsLeftPressed(_ repsLeft: Int) { set(PlanTargets.withRepsLeft(repsLeft, targets)) }

    private func set(_ targets: [SetTarget]) {
        guard let base else { return }
        // A new exercise has no rounds behind it to keep as they were.
        let isNew = savedExercise == nil
        let made = PlanTargets.setting(targets, on: base, round: isNew ? 1 : round, scope: isNew ? .fromNowOn : scope, rounds: editor.rounds)
        editor.edit(exercise: slotId, in: dayId) {
            $0.setTargets = made.setTargets
            $0.setTargetsByMicrocycle = made.setTargetsByMicrocycle
        }
    }

    // MARK: - From when

    /// One round is all there is in the last one, and a plan not under way has none behind it.
    var offersScope: Bool { editor.isActive && savedExercise != nil && round < editor.rounds }

    func scopeTitle(_ scope: PlanScope) -> String {
        switch scope {
        case .fromNowOn: return String(localized: "From Now On")
        case .onlyThisRound: return String(localized: "Only Round \(round)")
        }
    }

    func onScopePicked(_ scope: PlanScope) {
        guard scope != self.scope else { return }
        self.scope = scope
        guard isChanged else { return }
        set(targets)
    }

    private var isChanged: Bool {
        guard let base else { return false }
        return !PlanTargets.isSame(targets, base.setTargets(forMicrocycle: round))
    }

    /// "Pull Day A goes from 15 to 16 sets"
    var effectTitle: String {
        guard let day else { return "" }
        let now = editor.sets(in: day)
        if let before = editor.savedSets(of: dayId), before != now {
            return String(localized: "\(day.name) goes from \(before) to \(now) sets")
        }
        guard editor.isNew || isChanged else { return String(localized: "No change yet") }
        return String(localized: "\(day.name) has \(now) sets")
    }

    var effectDetail: String {
        var parts: [String] = []
        if let day, isChanged || editor.isNew, let minutes = editor.minutes(day) { parts.append(String(localized: "\(minutes) now.")) }
        parts.append(reach)
        return parts.joined(separator: " ")
    }

    /// Which rounds it reaches, and what happens to the others.
    private var reach: String {
        let rounds = editor.rounds
        guard offersScope else {
            return editor.isActive ? String(localized: "It starts with your next workout.") : String(localized: "In every round.")
        }
        guard scope == .fromNowOn else {
            let after = base.map { PlanTargets.text($0.setTargets(forMicrocycle: round + 1)) } ?? ""
            return String(localized: "Round \(round + 1) goes back to \(after).")
        }
        let later = base.map { PlanTargets.laterRounds(of: $0, after: round, rounds: rounds) } ?? []
        if let first = later.first {
            return String(localized: "Rounds \(round) to \(rounds). It replaces the targets set from round \(first).")
        }
        return round > 1
            ? String(localized: "Rounds \(round) to \(rounds). What you already did stays as you did it.")
            : String(localized: "Rounds \(round) to \(rounds).")
    }

    // MARK: - Beside it

    func onSwapPressed() {
        router.showPlanSwapView(delegate: PlanExerciseDelegate(editor: editor, dayId: dayId, slotId: slotId))
    }

    var hasRounds: Bool { editor.rounds > 1 }

    func onRoundsPressed() {
        hasOpenedRounds = true
        router.showPlanRoundsView(delegate: PlanExerciseDelegate(editor: editor, dayId: dayId, slotId: slotId))
    }

    /// Each set by itself, its kind, warm-ups, rest, notes and later rounds.
    func onMorePressed() {
        guard var shown = exercise else { return }
        shown.setTargets = targets
        let given = shown
        router.showSetTargetView(delegate: SetTargetDelegate(
            exercise: Binding(get: { given }, set: { self.take($0, given: given) }),
            scope: .template
        ))
    }

    private func take(_ edited: WorkoutTemplateExercise, given: WorkoutTemplateExercise) {
        guard let exercise else { return }
        let isRoundsEdited = edited.setTargetsByMicrocycle != given.setTargetsByMicrocycle
        editor.edit(exercise: slotId, in: dayId) {
            $0 = edited
            $0.setTargets = exercise.setTargets
        }
        if isRoundsEdited {
            // Later rounds were set by hand, so there is no one change to give them back from.
            base = self.exercise
            scope = .fromNowOn
        }
        guard !PlanTargets.isSame(edited.setTargets, given.setTargets) else { return }
        if isRoundsEdited {
            // The first round's targets are the plan's own; a later round's are kept from that round on.
            editor.edit(exercise: slotId, in: dayId) { current in
                guard round > 1 else {
                    current.setTargets = edited.setTargets
                    return
                }
                let later = current.setTargetsByMicrocycle.filter { $0.fromMicrocycle != round }
                current.setTargetsByMicrocycle = later + [MicrocycleSetTargets(fromMicrocycle: round, setTargets: edited.setTargets)]
            }
            base = self.exercise
        } else {
            set(edited.setTargets)
        }
    }

    func onTakeOutPressed() {
        editor.edit(day: dayId) { [slotId] in $0.exercises.removeAll { $0.id == slotId } }
        router.dismissScreen()
    }

    func onDonePressed() { router.dismissScreen() }

    /// A swap puts another exercise in this place, so what the other rounds go by changes with it.
    func onExerciseChanged() { findBase() }
}

extension PlanExercisePresenter {
    enum Event: LoggableEvent {
        case onAppear
        case onDisappear

        var eventName: String {
            switch self {
            case .onAppear: return "PlanExerciseView_Appear"
            case .onDisappear: return "PlanExerciseView_Disappear"
            }
        }

        var parameters: [String: Any]? { nil }
        var type: LogType { .analytic }
    }
}
