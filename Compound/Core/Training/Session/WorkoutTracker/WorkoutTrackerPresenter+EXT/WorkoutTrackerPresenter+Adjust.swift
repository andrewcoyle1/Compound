//
//  WorkoutTrackerPresenter+Adjust.swift
//  Compound
//
//  The rulers and the keypad: a set's figures in the units they are shown in, and writing them back.
//  A change goes straight into the workout, and on to the sets after it once it is over
//  (`notePendingEdit`). A set being fixed is changed on its copy.
//

import SwiftUI

/// One figure of a set and the ruler under it.
struct StageRuler: Identifiable, Equatable {
    let metric: StageMetric
    /// In the unit shown; `nil` until the set has one.
    let value: Double?
    let scale: RulerScale
    let lastTime: Double?
    let aim: ClosedRange<Double>?
    let unit: String

    var id: StageMetric { metric }

    /// The figure, large: "60", "1:52", "?".
    var figure: String { value.map(text) ?? "?" }

    /// A value as it reads on this ruler.
    func text(_ value: Double) -> String {
        metric == .time ? Format.duration(value) : value.formatted(.number.precision(.fractionLength(0...2)))
    }

    /// How far apart the marks are: a weight or a rep is worth a wide one.
    var gap: CGFloat {
        switch metric {
        case .weight: 22
        case .reps: 44
        case .distance, .time: 11
        }
    }
}

/// One of the gym's bands, and whether the set uses it.
struct StageBand: Identifiable, Equatable {
    let name: String
    let isOn: Bool

    var id: String { name }
}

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
        let last = lastTime(for: item)
        return SetKeyboardField.fields(for: item.set, trackingMode: item.exercise.trackingMode).compactMap { field in
            switch field {
            case .weight: weightRuler(for: item, last: last)
            case .reps: repsRuler(for: item, last: last)
            case .distance: distanceRuler(for: item, last: last)
            case .duration: timeRuler(for: item, last: last)
            }
        }
    }

    private func weightRuler(for item: StageSet, last: WorkoutSetModel?) -> StageRuler? {
        let unit = units(for: item.exercise).weightUnit
        let base = shownBase(of: item.set, unit: unit)
        let step = weightStep(for: item.exercise)
        let value = shownWeight(item.set.weightKg, base: base, unit: unit)
        guard let scale = Self.weightScale(step, base: base, holding: value) else { return nil }
        return StageRuler(
            metric: .weight,
            value: value,
            scale: scale,
            lastTime: shownWeight(last?.weightKg, base: base, unit: unit),
            aim: nil,
            unit: unit.abbreviation
        )
    }

    /// The weights the equipment makes, less a machine's own weight where that is left out. `nil`
    /// for bands, which are picked by name.
    static func weightScale(_ step: WeightStep, base: Double, holding value: Double?) -> RulerScale? {
        switch step.kind {
        case let .increment(size, lowest, highest):
            let low = lowest - base
            // With no top, room for far more than anyone lifts; the ruler draws only what is in sight.
            let high = max(highest.map { $0 - base } ?? low + size * 400, value ?? low)
            return RulerScale(range: min(low, value ?? low)...high, step: size, marksPerNumber: marksPerNumber(step: size))
        case .list(let weights):
            guard !weights.isEmpty else { return nil }
            return RulerScale(values: weights.map { ($0 - base).roundedToThousandths }, marksPerNumber: 2)
        case .bands:
            return nil
        }
    }

    /// A number every ten where the step divides it a few times, else every fourth mark.
    static func marksPerNumber(step: Double) -> Int {
        let marks = 10 / step
        let isWhole = abs(marks - marks.rounded()) < WeightStep.epsilon
        return isWhole && (2...10).contains(marks.rounded()) ? Int(marks.rounded()) : 4
    }

    private func repsRuler(for item: StageSet, last: WorkoutSetModel?) -> StageRuler {
        let target = item.set.isWarmup || item.set.isSubSet
            ? nil
            : item.exercise.setTargets.first { $0.setNumber == item.exercise.workingSetNumber(for: item.set) }
        let bounds = [target?.minReps, target?.maxReps].compactMap { $0 }.map(Double.init)
        return StageRuler(
            metric: .reps,
            value: item.set.reps.map(Double.init),
            scale: RulerScale(range: 1...200, step: 1, marksPerNumber: 1),
            lastTime: last?.reps.map(Double.init),
            aim: bounds.min().flatMap { low in bounds.max().map { low...$0 } },
            unit: String(localized: "reps")
        )
    }

    private func distanceRuler(for item: StageSet, last: WorkoutSetModel?) -> StageRuler {
        let unit = units(for: item.exercise).distanceUnit
        let shown = { (meters: Double?) in meters.map { UnitConversion.convertDistance($0, to: unit).roundedToThousandths } }
        return StageRuler(
            metric: .distance,
            value: shown(item.set.distanceMeters),
            scale: unit == .miles
                ? RulerScale(range: 0.1...100, step: 0.1, marksPerNumber: 5)
                : RulerScale(range: 10...50_000, step: 10, marksPerNumber: 10),
            lastTime: shown(last?.distanceMeters),
            aim: nil,
            unit: unit.abbreviation
        )
    }

    private func timeRuler(for item: StageSet, last: WorkoutSetModel?) -> StageRuler {
        StageRuler(
            metric: .time,
            value: item.set.durationSec.map(Double.init),
            scale: RulerScale(range: 1...10_800, step: 1, marksPerNumber: 10),
            lastTime: last?.durationSec.map(Double.init),
            aim: nil,
            unit: ""
        )
    }

    private func shownBase(of set: WorkoutSetModel, unit: ExerciseWeightUnit) -> Double {
        set.machineBaseKg.map { UnitConversion.convertWeight($0, to: unit) } ?? 0
    }

    private func shownWeight(_ weightKg: Double?, base: Double, unit: ExerciseWeightUnit) -> Double? {
        weightKg.map { (UnitConversion.convertWeight($0, to: unit) - base).roundedToThousandths }
    }

    // MARK: - Writing

    /// A figure from its ruler or the keypad, in the unit shown.
    func setFigure(_ metric: StageMetric, to value: Double) {
        guard let item = figureSet else { return }
        var set = item.set
        switch metric {
        case .weight:
            let unit = units(for: item.exercise).weightUnit
            let total = value + shownBase(of: set, unit: unit)
            set.weightKg = UnitConversion.convertWeightToKg(total, from: unit)
        case .reps:
            set.reps = max(1, Int(value.rounded()))
        case .distance:
            set.distanceMeters = UnitConversion.convertDistanceToMeters(value, from: units(for: item.exercise).distanceUnit)
        case .time:
            set.durationSec = max(1, Int(value.rounded()))
        }
        write(set, in: item.exercise.id)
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

    // MARK: - The keypad

    func onFigurePressed(_ ruler: StageRuler) {
        interactor.playHaptic(option: .selection)
        if stage.typing?.metric == ruler.metric { return onKeypadDone() }
        interactor.trackEvent(event: Event.keypadOpened)
        let value = abs(ruler.value ?? 0)
        let entry = switch ruler.metric {
        case .weight: KeypadEntry(value, fractionDigits: 2)
        case .reps: KeypadEntry(value, fractionDigits: 0, wholeDigits: 3)
        case .distance: KeypadEntry(value, fractionDigits: 2, wholeDigits: 5)
        case .time: KeypadEntry(Double(Self.digits(ofSeconds: Int(value))), fractionDigits: 0)
        }
        stage.typing = TrackerStage.Typing(metric: ruler.metric, entry: entry)
    }

    /// Each key sets the figure, so nothing typed is lost whatever comes next.
    func onKeypadChanged(_ entry: KeypadEntry) {
        guard let typing = stage.typing, let item = figureSet else { return }
        stage.typing?.entry = entry
        switch typing.metric {
        case .time:
            let digits = Int(entry.value)
            setFigure(.time, to: Double(digits / 100 * 60 + digits % 100))
        case .weight:
            // Typed on an assisted machine, a number is help, unless the set already adds weight.
            let isHelp = isAssisted(item.exercise) && (item.set.weightKg ?? 0) <= 0
            setFigure(.weight, to: isHelp ? -entry.value : entry.value)
        case .reps, .distance:
            // Emptied on the way to another number: the set keeps what it had.
            if entry.value > 0 { setFigure(typing.metric, to: entry.value) }
        }
    }

    func onKeypadDone() {
        stage.typing = nil
        commitPendingEdit()
    }

    /// 90 seconds are typed "130".
    static func digits(ofSeconds seconds: Int) -> Int { seconds / 60 * 100 + seconds % 60 }

    // MARK: - Fixing

    /// A tile: a logged set or a later one opens for fixing; the next set closes that again.
    func onTilePressed(_ tile: SetTile) {
        interactor.playHaptic(option: .selection)
        commitPendingEdit()
        stage.typing = nil
        stage.isListOpen = false
        if tile.id == nextLog?.setId {
            stage.fixing = nil
            stage.isAdjusting = true
            setFocus(tile.exerciseId, reason: .list)
            return
        }
        guard let item = stageSet(tile.id, in: tile.exerciseId) else { return }
        interactor.trackEvent(event: Event.fixOpened)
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
            if gone.contains(where: { $0.element.id == stage.fixing?.draft.id }) { onCancelFixPressed() }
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
