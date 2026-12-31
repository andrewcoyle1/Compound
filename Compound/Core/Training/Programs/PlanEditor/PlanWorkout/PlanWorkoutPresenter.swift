//
//  PlanWorkoutPresenter.swift
//  Compound
//

import SwiftUI

@Observable
@MainActor
final class PlanWorkoutPresenter {

    /// What a tap on an exercise does.
    enum Mode: Equatable {
        case opening
        /// Changing the order; this one moves.
        case moving(String)
        /// Picking the exercises to run together.
        case pairing(Set<String>)
    }

    private let interactor: PlanEditorInteractor
    private let router: PlanEditorRouter

    let editor: PlanEditor
    private(set) var dayId: String
    private(set) var mode: Mode = .opening

    init(interactor: PlanEditorInteractor, router: PlanEditorRouter, delegate: PlanWorkoutDelegate) {
        self.interactor = interactor
        self.router = router
        self.editor = delegate.editor
        self.dayId = delegate.dayId
    }

    func onViewAppear() { interactor.trackScreenEvent(event: Event.onAppear) }
    func onViewDisappear() { interactor.trackEvent(event: Event.onDisappear) }

    // MARK: - The workout

    /// It is gone when adding it was taken back from the list of changes.
    var day: WorkoutTemplateModel? { editor.day(dayId) }

    var exercises: [WorkoutTemplateExercise] { day?.exercises ?? [] }

    var round: Int { editor.round(of: dayId) }

    var subtitle: String {
        switch mode {
        case .opening where exercises.isEmpty: return String(localized: "a rest day until you add an exercise")
        case .opening: return String(localized: "tap one to change it, hold to move it")
        case .moving: return String(localized: "drag it, or use the arrows")
        case .pairing: return String(localized: "tap the ones to do together")
        }
    }

    func stripDetail(_ day: WorkoutTemplateModel) -> String {
        day.exercises.isEmpty ? String(localized: "rest") : Format.sets(Double(editor.sets(in: day)))
    }

    func targets(_ exercise: WorkoutTemplateExercise) -> String {
        PlanTargets.text(exercise.setTargets(forMicrocycle: round))
    }

    /// What changed about it, or how hard its sets are.
    func detail(_ exercise: WorkoutTemplateExercise) -> String? {
        let subject = PlanChange.Subject.exercise(dayId: dayId, slotId: exercise.id)
        if let change = editor.changes.first(where: { $0.subject == subject }) { return change.detail }
        if let name = standInName(exercise) { return String(localized: "\(name) in round \(round)") }
        if let letter = exercise.supersetGroupId.flatMap({ DefineWorkoutRules.supersetLetters(exercises)[$0] }) {
            return String(localized: "Superset \(letter)")
        }
        return PlanTargets.repsLeft(exercise.setTargets(forMicrocycle: round)).map { String(localized: "\($0) left at the end") }
    }

    /// Exercises taken out, which stay dashed until Save.
    var takenOut: [WorkoutTemplateExercise] {
        (editor.savedDay(dayId)?.exercises ?? []).filter { before in !exercises.contains { $0.id == before.id } }
    }

    var setsText: String { (day.map(editor.sets) ?? 0).formatted() }

    /// "sets, ~40 min", and what it was when that changed.
    var unitText: String {
        guard let day, let minutes = editor.minutes(day) else { return String(localized: "sets") }
        if editor.lastSave == nil, let before = editor.savedSets(of: dayId), before != editor.sets(in: day) {
            return String(localized: "sets, \(minutes), was \(before)")
        }
        return String(localized: "sets, \(minutes)")
    }

    // MARK: - Only sometimes

    /// What takes its place in the round shown, and only then.
    private func standIn(_ exercise: WorkoutTemplateExercise) -> StandIn? {
        interactor.standIns.first {
            $0.planId == editor.plan.id && $0.slotId == exercise.id && $0.exerciseId == exercise.exercise.id && $0.round == round
        }
    }

    func standInName(_ exercise: WorkoutTemplateExercise) -> String? {
        standIn(exercise).flatMap { found in interactor.allExercises.first { $0.id == found.replacementId }?.name }
    }

    func onDropStandInPressed(_ exercise: WorkoutTemplateExercise) {
        guard let found = standIn(exercise) else { return }
        interactor.dropStandIns([found.id])
        interactor.playHaptic(option: .selection)
    }

    /// The gyms that can't do all of it. A plan never saved has no place to keep a swap for.
    var gymNotes: [PlanGymNote] {
        guard !editor.isNew, let day else { return [] }
        return Array(PlanGymNote.notes(
            for: day, planId: editor.plan.id, gyms: interactor.gymProfiles, usualId: interactor.favouriteGymProfile?.id, standIns: interactor.standIns
        ).prefix(3))
    }

    func onGymPressed(_ note: PlanGymNote) {
        router.showPlanGymView(delegate: PlanGymDelegate(editor: editor, dayId: dayId, gym: note.gym))
    }

    /// "20 min over your usual 45", when it is well over and something would help.
    var overText: String? {
        guard let day, !day.exercises.isEmpty, let usual = PlanTime.usualMinutes(interactor.workoutSessions) else { return nil }
        let over = TodaysWorkoutCardPresenter.aboutMinutes(editor.seconds(day)) - usual
        guard over >= PlanTime.overBy, !PlanTime.ways(for: dayId, in: editor.plan, seconds: editor.seconds).isEmpty else { return nil }
        return String(localized: "\(over) min over your usual \(usual)")
    }

    func onOverPressed() { router.showPlanTimeView(delegate: PlanWorkoutDelegate(editor: editor, dayId: dayId)) }

    // MARK: - The one thing to do

    enum Main { case add, save, done, pair }

    var main: Main {
        switch mode {
        case .moving: return .done
        case .pairing: return .pair
        case .opening: return !editor.isNew && !editor.changes.isEmpty ? .save : .add
        }
    }

    var isMainEnabled: Bool {
        switch main {
        case .save: return editor.canSave
        case .pair: return picked.count > 1
        case .add, .done: return !editor.isSaving
        }
    }

    func onMainPressed() async {
        switch main {
        case .add: onAddPressed()
        case .done: mode = .opening
        case .pair: pair()
        case .save: await save()
        }
    }

    private func save() async {
        interactor.trackEvent(event: Event.saveStart)
        do {
            try await editor.save()
            interactor.trackEvent(event: Event.saveSuccess)
            interactor.playHaptic(option: .success)
            // The plan says what was saved, and has the way back.
            router.dismissScreen()
        } catch {
            interactor.trackEvent(event: Event.saveFail(error: error))
            interactor.playHaptic(option: .error)
            router.showAlert(title: String(localized: "Unable to Save Mesocycle"), error: error)
        }
    }

    func onChangesPressed() { router.showPlanChangesView(delegate: PlanEditorDelegate(editor: editor)) }

    // MARK: - Exercises

    func onDayPicked(_ id: String) {
        guard id != dayId else { return }
        dayId = id
        mode = .opening
        interactor.playHaptic(option: .selection)
    }

    func onExercisePressed(_ exercise: WorkoutTemplateExercise) {
        switch mode {
        case .opening:
            router.showPlanExerciseView(delegate: PlanExerciseDelegate(editor: editor, dayId: dayId, slotId: exercise.id))
        case .moving:
            mode = .moving(exercise.id)
        case .pairing(var picked):
            if picked.remove(exercise.id) == nil { picked.insert(exercise.id) }
            mode = .pairing(picked)
            interactor.playHaptic(option: .selection)
        }
    }

    func onAddPressed() {
        let dayId = dayId
        router.showExercisesPickerView(delegate: ExercisesPickerDelegate(addedExercises: Binding(
            get: { self.editor.day(dayId)?.exercises ?? [] },
            set: { exercises in self.editor.edit(day: dayId) { $0.exercises = Self.filled(exercises, before: $0.exercises) } }
        )))
    }

    /// The picker adds an exercise with one set. In a plan it starts with three, like one added to a
    /// workout under way.
    static func filled(_ exercises: [WorkoutTemplateExercise], before: [WorkoutTemplateExercise]) -> [WorkoutTemplateExercise] {
        exercises.map { exercise in
            guard !before.contains(where: { $0.id == exercise.id }), exercise.setTargets.count == 1 else { return exercise }
            var result = exercise
            result.setTargets = PlanTargets.withSets(3, exercise.setTargets)
            return result
        }
    }

    func onTakeOutPressed(_ exercise: WorkoutTemplateExercise) {
        editor.edit(day: dayId) { $0.exercises.removeAll { $0.id == exercise.id } }
    }

    func onPutBackPressed(_ exercise: WorkoutTemplateExercise) {
        editor.undo(.exercise(dayId: dayId, slotId: exercise.id))
    }

    func onSwapPressed(_ exercise: WorkoutTemplateExercise) {
        router.showPlanSwapView(delegate: PlanExerciseDelegate(editor: editor, dayId: dayId, slotId: exercise.id))
    }

    // MARK: - The order

    var movingPlace: Int? {
        guard case .moving(let id) = mode else { return nil }
        return exercises.firstIndex { $0.id == id }
    }

    func onMovePressed(_ exercise: WorkoutTemplateExercise) { mode = .moving(exercise.id) }

    func onStepPressed(_ step: Int) {
        guard let place = movingPlace else { return }
        move(from: place, to: place + step)
    }

    func onDropped(_ draggedId: String, on exercise: WorkoutTemplateExercise) {
        guard let from = exercises.firstIndex(where: { $0.id == draggedId }), let target = exercises.firstIndex(where: { $0.id == exercise.id }) else { return }
        move(from: from, to: target)
    }

    /// A superset moves as one, and nothing lands inside another (`DefineWorkoutRules.moving`).
    private func move(from: Int, to target: Int) {
        guard exercises.indices.contains(target), from != target else { return }
        editor.edit(day: dayId) { day in
            day.exercises = DefineWorkoutRules.moving(day.exercises, from: IndexSet(integer: from), to: target > from ? target + 1 : target)
        }
        interactor.playHaptic(option: .selection)
    }

    // MARK: - Supersets

    var picked: Set<String> {
        if case .pairing(let ids) = mode { return ids }
        return []
    }

    var canPair: Bool { exercises.count > 1 }

    func onPairPressed(_ exercise: WorkoutTemplateExercise? = nil) {
        mode = .pairing(Set([exercise?.id].compactMap { $0 }))
    }

    func onPairCancelled() { mode = .opening }

    private func pair() {
        let ids = picked
        guard ids.count > 1 else { return }
        editor.edit(day: dayId) { $0.exercises = DefineWorkoutRules.grouping(ids, in: $0.exercises, groupId: UUID().uuidString) }
        mode = .opening
        interactor.trackEvent(event: Event.supersetCreated(count: ids.count))
        interactor.playHaptic(option: .success)
    }

    func onUnpairPressed(_ exercise: WorkoutTemplateExercise) {
        editor.edit(day: dayId) { $0.exercises = DefineWorkoutRules.removingFromSuperset(exercise.id, in: $0.exercises) }
        interactor.trackEvent(event: Event.supersetRemoved)
    }

    // MARK: - The workout itself

    func onRenamePressed() {
        guard let day else { return }
        router.showRenameWorkoutTemplateModelView(delegate: RenameWorkoutTemplateModelDelegate(initialName: day.name) { [editor] name in
            editor.edit(day: day.id) { $0.name = name }
        })
    }

    var canTakeOutDay: Bool { editor.plan.workoutTemplates.count > 1 }

    func onTakeOutDayPressed() {
        guard canTakeOutDay else { return }
        let id = dayId
        editor.edit { $0.workoutTemplates.removeAll { $0.id == id } }
        router.dismissScreen()
    }
}

extension PlanWorkoutPresenter {
    enum Event: LoggableEvent {
        case onAppear
        case onDisappear
        case saveStart
        case saveSuccess
        case saveFail(error: Error)
        case supersetCreated(count: Int)
        case supersetRemoved

        var eventName: String {
            switch self {
            case .onAppear: return "PlanWorkoutView_Appear"
            case .onDisappear: return "PlanWorkoutView_Disappear"
            case .saveStart: return "PlanWorkoutView_Save_Start"
            case .saveSuccess: return "PlanWorkoutView_Save_Success"
            case .saveFail: return "PlanWorkoutView_Save_Fail"
            case .supersetCreated: return "PlanWorkoutView_Superset_Created"
            case .supersetRemoved: return "PlanWorkoutView_Superset_Removed"
            }
        }

        var parameters: [String: Any]? {
            switch self {
            case .saveFail(let error): return error.eventParameters
            case .supersetCreated(let count): return ["exercise_count": count]
            default: return nil
            }
        }

        var type: LogType {
            if case .saveFail = self { return .severe }
            return .analytic
        }
    }
}
