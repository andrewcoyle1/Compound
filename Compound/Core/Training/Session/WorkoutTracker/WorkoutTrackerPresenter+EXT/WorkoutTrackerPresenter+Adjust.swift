//
//  WorkoutTrackerPresenter+Adjust.swift
//  Compound
//
//  The rulers and the keypad: a set's figures in the units they are shown in, and writing them back.
//  A change goes straight into the workout, and on to the sets after it once it is over
//  (`notePendingEdit`). A set being fixed is changed on its copy.
//

import SwiftUI

extension WorkoutTrackerPresenter {

    /// Assisted weights go down to body weight, which is 0 and reads "body".
    func isAssisted(_ exercise: WorkoutExerciseModel) -> Bool {
        interactor.isAssisted(templateId: exercise.templateId)
    }

    func weightStep(for exercise: WorkoutExerciseModel) -> WeightStep {
        let step = WeightStepper.steps(for: exercise, profile: interactor.workoutGymProfile, unit: units(for: exercise).weightUnit)
        let library = exercise.libraryModel(in: interactor.allExercises)
        return library?.isAssisted == true ? step.assisted(bodyweightOnly: library?.isBodyweight == true) : step
    }

    // MARK: - The rulers

    /// The rulers of the set on screen, in the order they are read.
    var rulers: [StageRuler] {
        guard let item = figureSet else { return [] }
        return setRulers(for: item).all(lastTime: lastTime(for: item))
    }

    private func setRulers(for item: StageSet) -> SetRulers {
        let units = units(for: item.exercise)
        return SetRulers(
            set: item.set,
            exercise: item.exercise,
            step: weightStep(for: item.exercise),
            weightUnit: units.weightUnit,
            distanceUnit: units.distanceUnit
        )
    }

    /// The weights the equipment makes (`SetRulers.weightScale`).
    static func weightScale(_ step: WeightStep, base: Double, holding value: Double?) -> RulerScale? {
        SetRulers.weightScale(step, base: base, holding: value)
    }

    static func marksPerNumber(step: Double) -> Int { SetRulers.marksPerNumber(step: step) }

    // MARK: - Writing

    /// A figure from its ruler or the keypad, in the unit shown.
    func setFigure(_ metric: StageMetric, to value: Double) {
        guard let item = figureSet else { return }
        write(setRulers(for: item).setting(metric, to: value), in: item.exercise.id)
    }

    /// One mark up or down, for the largest text, which has buttons in place of the ruler.
    func onStepPressed(_ ruler: StageRuler, by marks: Int) {
        // With nothing yet, the first tap picks the lightest there is, or last time's.
        let start = ruler.value ?? ruler.lastTime ?? ruler.scale.range.lowerBound
        let next = ruler.value == nil ? start : ruler.scale.value(at: ruler.scale.mark(for: start) + marks)
        interactor.playHaptic(option: .selection)
        setFigure(ruler.metric, to: next)
    }

    /// A tap on "last time 60".
    func onLastTimePressed(_ ruler: StageRuler) {
        guard let last = ruler.lastTime else { return }
        interactor.playHaptic(option: .selection)
        interactor.trackEvent(event: Event.lastTimeUsed)
        setFigure(ruler.metric, to: last)
    }

    private func write(_ set: WorkoutSetModel, in exerciseId: String) {
        if stage.fixing?.draft.id == set.id {
            stage.fixing?.draft = set
            return
        }
        guard var exercise = workoutSession.exercises.first(where: { $0.id == exerciseId }),
              let index = exercise.sets.firstIndex(where: { $0.id == set.id }), exercise.sets[index] != set else { return }
        exercise.sets[index] = set
        replaceExercise(exercise)
    }

    // MARK: - Bands

    /// The gym's bands for the exercise, with those on the set.
    var bands: [StageBand] {
        guard let item = figureSet, item.exercise.trackingMode == .weightReps else { return [] }
        let chosen = item.set.bands ?? []
        return weightStep(for: item.exercise).bands.map { StageBand(name: $0, isOn: chosen.contains($0)) }
    }

    func onBandPressed(_ name: String) {
        guard let item = figureSet else { return }
        var set = item.set
        var chosen = set.bands ?? []
        if let index = chosen.firstIndex(of: name) { chosen.remove(at: index) } else { chosen.append(name) }
        set.bands = chosen.isEmpty ? nil : chosen
        interactor.playHaptic(option: .selection)
        write(set, in: item.exercise.id)
    }

    // MARK: - The next set, opened

    /// The rulers for the next set while the rest runs on.
    func onNextSetPressed() {
        guard let next = nextSet else { return }
        interactor.playHaptic(option: .selection)
        interactor.trackEvent(event: Event.adjustOpened)
        stage.isAdjusting = true
        setFocus(next.exercise.id, reason: .list)
    }

    /// The next set's figures were opened over a running rest, which closing them goes back to. A drop or
    /// mini-set keeps its figures up, so there is nothing to go back to.
    var canGoBackToRest: Bool {
        stage.isAdjusting && runningRestEnd != nil && nextSet?.set.isSubSet == false
    }

    /// Whether the next set can be closed or deleted from over the button.
    var showsNextSetActions: Bool { stage.isNextOpen || canGoBackToRest }

    /// Done with the next set's figures, and nothing logged.
    func onNextSetClosed() {
        interactor.playHaptic(option: .selection)
        stage.typing = nil
        commitPendingEdit()
        stage.isNextOpen = false
        stage.isAdjusting = false
    }

    // MARK: - The keypad

    func onFigurePressed(_ ruler: StageRuler) {
        interactor.playHaptic(option: .selection)
        if stage.typing?.metric == ruler.metric { return onKeypadDone() }
        interactor.trackEvent(event: Event.keypadOpened)
        stage.typing = TrackerStage.Typing(metric: ruler.metric, entry: SetTyping.entry(for: ruler))
    }

    /// Each key sets the figure, so nothing typed is lost whatever comes next.
    func onKeypadChanged(_ entry: KeypadEntry) {
        guard let typing = stage.typing, let item = figureSet else { return }
        stage.typing?.entry = entry
        let isHelp = isAssisted(item.exercise) && (item.set.weightKg ?? 0) <= 0
        if let value = SetTyping.value(of: entry, metric: typing.metric, isHelp: isHelp) { setFigure(typing.metric, to: value) }
    }

    func onKeypadDone() {
        stage.typing = nil
        commitPendingEdit()
    }

    /// 90 seconds are typed "130".
    static func digits(ofSeconds seconds: Int) -> Int { SetTyping.digits(ofSeconds: seconds) }

    // MARK: - Fixing

    /// A tile: a logged set or a later one opens for fixing. The next set closes that again, and shows what can
    /// be done with it; a second tap puts that away.
    func onTilePressed(_ tile: SetTile) {
        interactor.playHaptic(option: .selection)
        commitPendingEdit()
        stage.typing = nil
        stage.isListOpen = false
        if tile.id == nextLog?.setId {
            stage.isNextOpen = stage.fixing != nil || !stage.isNextOpen
            stage.fixing = nil
            stage.isAdjusting = true
            setFocus(tile.exerciseId, reason: .list)
            return
        }
        guard let item = stageSet(tile.id, in: tile.exerciseId) else { return }
        interactor.trackEvent(event: Event.fixOpened)
        stage.isNextOpen = false
        stage.fixing = TrackerStage.Fix(exerciseId: tile.exerciseId, draft: item.set)
    }

    func onCancelFixPressed() {
        stage.fixing = nil
        stage.typing = nil
    }

    func onSaveFixPressed() {
        guard let fixing = stage.fixing else { return }
        onCancelFixPressed()
        guard let current = stageSet(fixing.draft.id, in: fixing.exerciseId)?.set else { return }
        interactor.playHaptic(option: .success)
        interactor.trackEvent(event: Event.fixSaved)
        // Only the figures: it may have been logged from the Lock Screen while it was open.
        var set = current
        set.weightKg = fixing.draft.weightKg
        set.level = fixing.draft.level
        set.reps = fixing.draft.reps
        set.durationSec = fixing.draft.durationSec
        set.distanceMeters = fixing.draft.distanceMeters
        set.bands = fixing.draft.bands
        guard set != current else { return }
        updateSet(set, in: fixing.exerciseId)
        flushSave()
        if set.completedAt != nil, set.id == lastLogged?.set.id { applyLiveProgression(after: set, in: fixing.exerciseId) }
    }

    // MARK: - Deleted sets

    /// Sets that have just gone, so that the strip can offer them back.
    func noteRemovedSets(comparedTo old: WorkoutSessionModel) {
        for oldExercise in old.exercises {
            guard let exercise = workoutSession.exercises.first(where: { $0.id == oldExercise.id }) else { continue }
            let ids = Set(exercise.sets.map(\.id))
            let gone = oldExercise.sets.enumerated().filter { !ids.contains($0.element.id) }
            // Only a deletion: sets replaced by others, as splitting sides does, are not one.
            guard !gone.isEmpty, ids.isSubset(of: Set(oldExercise.sets.map(\.id))) else { continue }
            stage.removed = TrackerStage.Removed(exerciseId: exercise.id, sets: gone.map { RemovedSet(offset: $0.offset, set: $0.element) })
            stage.isNextOpen = false
            if gone.contains(where: { $0.element.id == stage.fixing?.draft.id }) { onCancelFixPressed() }
            if gone.contains(where: { $0.element.id == hold?.setId }) { hold = nil }
        }
    }

    func onPutBackPressed() {
        guard let removed = stage.removed,
              var exercise = workoutSession.exercises.first(where: { $0.id == removed.exerciseId }) else { return }
        for item in removed.sets where !exercise.sets.contains(where: { $0.id == item.set.id }) {
            exercise.sets.insert(item.set, at: min(item.offset, exercise.sets.count))
        }
        stage.removed = nil
        replaceExercise(exercise)
        interactor.playHaptic(option: .success)
        interactor.trackEvent(event: Event.setPutBack)
    }

    /// Puts a set logged on the wrong exercise where it belongs.
    func onMoveSet(_ setId: String, to exerciseId: String) {
        guard let moved = ActiveWorkout.moving(setId: setId, to: exerciseId, in: workoutSession.exercises) else { return }
        onCancelFixPressed()
        workoutSession.updateExercises(moved)
        // Moved, not deleted.
        stage.removed = nil
        flushSave()
        interactor.playHaptic(option: .success)
        interactor.trackEvent(event: Event.setMoved)
        refreshLiveActivity()
    }
}
