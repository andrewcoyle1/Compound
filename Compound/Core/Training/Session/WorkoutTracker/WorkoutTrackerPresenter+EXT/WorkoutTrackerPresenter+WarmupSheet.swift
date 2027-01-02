//
//  WorkoutTrackerPresenter+WarmupSheet.swift
//  Compound
//
//  "+", then Warm-Up: the ramp worked out for the next working set, to pick from and change before any of it
//  goes into the workout.
//

import Foundation

extension WorkoutTrackerPresenter {

    var canAddWarmup: Bool {
        guard let mode = currentExercise?.trackingMode else { return false }
        return mode == .weightReps || mode == .repsOnly
    }

    // MARK: - Opening

    func onWarmupPressed() {
        guard let exercise = currentExercise else { return }
        let rows = warmupNeedsWeight(exercise) ? [] : suggestedWarmups(for: exercise)
        stage.warmup = WarmupDraft(exerciseId: exercise.id, rows: rows)
        stage.sheet = .warmUp
        interactor.trackEvent(event: Event.warmupSheetOpened)
    }

    /// The ramp with a check on each, or only on the heaviest once the muscles are warm. Those already in the
    /// exercise are left unchecked; when all are, one more between them is offered.
    private func suggestedWarmups(for exercise: WorkoutExerciseModel) -> [WarmupDraft.Row] {
        let count = planSlot(of: exercise)?.warmupSetCount
        // A machine with levels, bands or body weight has no ramp: one lighter or easier set.
        let hasRamp = (firstWorkingSet(of: exercise)?.weightKg ?? 0) != 0 && exercise.trackingMode == .weightReps
        var ramp = hasRamp ? coldWarmups(for: exercise, count: count.flatMap { $0 > 0 ? $0 : nil }) : []
        if ramp.isEmpty { ramp = coldWarmups(for: exercise, count: 1) }
        let needed = warmNeeded(for: exercise, of: ramp.count)?.count ?? ramp.count
        let rows = ramp.enumerated().map { offset, set in
            let isIn = exercise.hasWarmup(like: set)
            return WarmupDraft.Row(set: set, isPicked: !isIn && offset >= ramp.count - needed, isAlreadyIn: isIn)
        }
        guard rows.allSatisfy(\.isAlreadyIn), let extra = warmupBetween(ramp, for: exercise) else { return rows }
        return (rows + [WarmupDraft.Row(set: extra, isPicked: true, isAlreadyIn: false)])
            .sorted { ($0.set.weightKg ?? 0) < ($1.set.weightKg ?? 0) }
    }

    /// From a ramp of one more, the warm-up furthest from those there are.
    private func warmupBetween(_ ramp: [WorkoutSetModel], for exercise: WorkoutExerciseModel) -> WorkoutSetModel? {
        let weights = ramp.compactMap(\.weightKg)
        guard let working = firstWorkingSet(of: exercise)?.weightKg, working > 0, !weights.isEmpty else { return nil }
        let distance = { (set: WorkoutSetModel) in weights.map { abs($0 - (set.weightKg ?? 0)) }.min() ?? 0 }
        return coldWarmups(for: exercise, count: ramp.count + 1)
            .filter { ($0.weightKg ?? working) < working && distance($0) > 0 }
            .max { distance($0) < distance($1) }
    }

    /// Why some of the ramp isn't needed, and how much of it is. The plan's own number is never cut.
    private func warmNeeded(for exercise: WorkoutExerciseModel, of count: Int) -> WarmNote? {
        guard planSlot(of: exercise)?.warmupSetCount == nil else { return nil }
        let warmedBy = warmedBy(exercise)
        guard !warmedBy.isEmpty else { return nil }
        let needed = WarmMuscles.count(
            of: count,
            workingReps: firstWorkingSet(of: exercise)?.reps,
            type: exercise.libraryModel(in: interactor.allExercises)?.type
        )
        return needed < count ? warmNote(for: exercise, warmedBy: warmedBy, count: needed) : nil
    }

    private func warmupNeedsWeight(_ exercise: WorkoutExerciseModel) -> Bool {
        firstWorkingSet(of: exercise).map { lacksWeight($0, in: exercise) } ?? false
    }

    // MARK: - What it shows

    var warmupSheet: WarmupSheetContent? {
        guard let draft = stage.warmup, let exercise = workoutSession.exercises.first(where: { $0.id == draft.exerciseId }) else { return nil }
        let working = firstWorkingSet(of: exercise)
        return WarmupSheetContent(
            before: working.map { figuresText(StageSet(exercise: exercise, set: $0)) },
            needsWeight: warmupNeedsWeight(exercise),
            warmNote: draft.rows.isEmpty ? nil : warmNeeded(for: exercise, of: draft.rows.count),
            rows: draft.rows.map { row in
                let item = StageSet(exercise: exercise, set: row.set)
                let rulers = setRulers(for: item).all(lastTime: nil)
                return WarmupRow(
                    id: row.set.id,
                    rulers: rulers,
                    loading: loading(for: item),
                    isPicked: row.isPicked,
                    isAlreadyIn: row.isAlreadyIn,
                    isOpen: draft.openId == row.set.id
                )
            }
        )
    }

    // MARK: - Choosing

    func onWarmupPicked(_ id: String) {
        guard let index = stage.warmup?.rows.firstIndex(where: { $0.set.id == id }) else { return }
        interactor.playHaptic(option: .selection)
        stage.warmup?.rows[index].isPicked.toggle()
    }

    func onWarmupChangePressed(_ id: String) {
        interactor.playHaptic(option: .selection)
        // Read before the write: reading `stage` inside an assignment to it stops the app.
        let isOpen = stage.warmup?.openId == id
        stage.warmup?.openId = isOpen ? nil : id
    }

    /// One mark up or down. A warm-up worth changing is one to add.
    func onWarmupStepped(_ id: String, _ ruler: StageRuler, by marks: Int) {
        guard let draft = stage.warmup, let index = draft.rows.firstIndex(where: { $0.set.id == id }),
              let exercise = workoutSession.exercises.first(where: { $0.id == draft.exerciseId }) else { return }
        let item = StageSet(exercise: exercise, set: draft.rows[index].set)
        interactor.playHaptic(option: .selection)
        let changed = setRulers(for: item).setting(ruler.metric, to: ruler.stepped(by: marks))
        stage.warmup?.rows[index] = WarmupDraft.Row(set: changed, isPicked: true, isAlreadyIn: false)
    }

    // MARK: - Adding

    func onAddWarmupsPressed() {
        guard let draft = stage.warmup, var exercise = workoutSession.exercises.first(where: { $0.id == draft.exerciseId }) else { return }
        stage.warmup = nil
        let picked = draft.rows.filter(\.isPicked).map(\.set)
        guard !picked.isEmpty else { return }
        for warmup in picked { exercise.insertWarmup(warmup) }
        replaceExercise(exercise)
        interactor.playHaptic(option: .success)
        interactor.trackEvent(event: Event.warmupsAdded(count: picked.count))
        refreshLiveActivity()
    }

    /// One with nothing in it, its figures opened to fill in.
    func onEmptyWarmupPressed() {
        guard let id = stage.warmup?.exerciseId, let authorId = interactor.currentUser?.userId,
              var exercise = workoutSession.exercises.first(where: { $0.id == id }) else { return }
        stage.warmup = nil
        exercise.insertWarmup(WorkoutSetModel(id: UUID().uuidString, authorId: authorId, index: 1, isWarmup: true, dateCreated: .now))
        stage.isAdjusting = true
        replaceExercise(exercise)
        interactor.playHaptic(option: .success)
        interactor.trackEvent(event: Event.emptyWarmupAdded)
        refreshLiveActivity()
    }

    /// The rulers of the working set the warm-ups wait for.
    func onPickWarmupWeightPressed() {
        guard let id = stage.warmup?.exerciseId, let exercise = workoutSession.exercises.first(where: { $0.id == id }),
              let working = firstWorkingSet(of: exercise) else { return }
        stage.warmup = nil
        if working.id == nextLog?.setId {
            stage.isAdjusting = true
        } else {
            stage.fixing = TrackerStage.Fix(exerciseId: id, draft: working)
        }
        interactor.trackEvent(event: Event.adjustOpened)
    }
}

/// The sheet's suggestions as they are picked and changed, before they are in the workout.
struct WarmupDraft: Equatable {
    struct Row: Equatable {
        var set: WorkoutSetModel
        var isPicked: Bool
        /// The exercise has one of the same weight.
        let isAlreadyIn: Bool
    }

    let exerciseId: String
    var rows: [Row]
    /// The one being changed.
    var openId: String?
}

extension WorkoutExerciseModel {

    /// Whether it has a warm-up of the same weight or level.
    func hasWarmup(like set: WorkoutSetModel) -> Bool {
        warmups.contains {
            if let weight = set.weightKg, let other = $0.weightKg { return abs(weight - other) < WeightStep.epsilon }
            return set.level != nil && $0.level == set.level
        }
    }

    /// Puts a warm-up before the first heavier one still to do, else after the last.
    mutating func insertWarmup(_ warmup: WorkoutSetModel) {
        let heavier = sets.firstIndex { other in
            guard other.isWarmup, other.completedAt == nil, let weight = warmup.weightKg, let otherWeight = other.weightKg else { return false }
            return otherWeight > weight
        }
        let afterLast = sets.lastIndex(where: \.isWarmup).map { $0 + 1 } ?? 0
        sets.insert(warmup, at: heavier ?? afterLast)
        sets = sets.renumbered
    }
}
