//
//  WorkoutTrackerPresenter+Stage.swift
//  Compound
//
//  What the workout screen shows now, and the words and figures around it: the header, the sets
//  across the top, the set just done and the one that comes next.
//

import SwiftUI

extension WorkoutTrackerPresenter {

    var moment: StageMoment {
        if !workoutSession.exercises.contains(where: { !$0.sets.isEmpty }) { return .empty }
        if stage.isListOpen { return .list }
        if !isActive { return .paused }
        if stage.fixing != nil { return .fixing }
        guard let next = nextSet else { return .allDone }
        if hold?.setId == next.set.id { return .holding }
        // Nothing left on this exercise: the next one is offered, and nothing jumps to it.
        if !openMembers.contains(where: { $0.id == next.exercise.id }) { return .between }
        // A drop or mini-set follows in a few breaths: its figures stay up.
        if stage.isAdjusting || next.set.isSubSet { return .set }
        return isRestActive ? .between : .set
    }

    /// The set whose figures are on screen: the one being fixed, else the next.
    var figureSet: StageSet? {
        if let fixing = stage.fixing, let exercise = workoutSession.exercises.first(where: { $0.id == fixing.exerciseId }) {
            return StageSet(exercise: exercise, set: fixing.draft)
        }
        return nextSet.map(carryingEdit)
    }

    /// An edit still being made reaches the sets after it once it is over. Shown at once.
    private func carryingEdit(_ item: StageSet) -> StageSet {
        guard let original = pendingEdit, original.id != item.set.id,
              let edit = item.exercise.sets.first(where: { $0.id == original.id }) else { return item }
        var exercise = item.exercise
        exercise.sets = ActiveWorkout.propagate(edit: edit, original: original, in: exercise.sets)
        return StageSet(exercise: exercise, set: exercise.sets.first { $0.id == item.set.id } ?? item.set)
    }

    // MARK: - Header

    /// "1 of 5", the open exercise's place in the workout; "A of A and B · round 2 of 3" in a superset.
    var placeText: String {
        let members = openMembers
        if members.count > 1, let current = currentExercise, let letter = ActiveWorkout.memberLetter(of: current, in: members) {
            let letters = members.compactMap { ActiveWorkout.memberLetter(of: $0, in: members) }.formatted(.list(type: .and))
            let rounds = members.map(\.workingSetCount).max() ?? 0
            let round = min(rounds, current.loggedSetCount + (ActiveWorkout.currentSet(in: current) == nil ? 0 : 1))
            return String(localized: "\(letter) of \(letters) · round \(round) of \(rounds)")
        }
        let position = (blockOrder.firstIndex { $0.contains(currentExercise?.id ?? "") } ?? 0) + 1
        return String(localized: "\(position) of \(blockOrder.count)")
    }

    func onNamePressed() {
        interactor.playHaptic(option: .selection)
        if !stage.isListOpen { interactor.trackEvent(event: Event.listOpened) }
        stage.typing = nil
        stage.isListOpen.toggle()
    }

    /// Opens an exercise from the list. A set begun on another keeps its figures.
    func onListExercisePressed(_ exerciseId: String) {
        interactor.playHaptic(option: .selection)
        interactor.trackEvent(event: Event.exerciseSelected)
        stage.settle()
        stage.isAdjusting = true
        setFocus(exerciseId, reason: .list)
    }

    // MARK: - The sets across the top

    var tiles: [SetTile] {
        let nowId = figureSet?.set.id
        let members = openMembers.map { member in
            nextSet.map(carryingEdit).flatMap { $0.exercise.id == member.id ? $0.exercise : nil } ?? member
        }
        return ActiveWorkout.tiles(for: members, nowId: nowId, units: units(for:))
    }

    // MARK: - Around the figures

    /// What `set` was last session.
    func lastTime(for item: StageSet) -> WorkoutSetModel? {
        ActiveWorkout.lastSet(for: item.set, in: item.exercise, last: previousExercise(for: item.exercise))
    }

    /// The line under the figures: what was logged while away, why today's numbers changed, or the
    /// exercise's note.
    var noteLine: String? {
        if let progressionNote { return progressionNote }
        guard let item = figureSet else { return nil }
        if let repsSoFar { return String(localized: "\(repsSoFar) reps so far") }
        if item.set.side == .left { return String(localized: "Left side. The right copies it.") }
        if item.exercise.levels == nil, isAssisted(item.exercise), (item.set.weightKg ?? 0) <= 0 { return String(localized: "Past “body”, it adds weight instead") }
        if item.set.kind == .amrap, !item.set.isSubSet { return String(localized: "As many as you can on this one") }
        if lastTime(for: item) == nil, previousExercise(for: item.exercise) == nil {
            return needsWeight
                ? String(localized: "First time. Slide the ruler, or tap the ? to type it.")
                : String(localized: "First time, so there’s nothing to copy")
        }
        return [item.exercise.planNotes, item.exercise.notes]
            .compactMap { $0?.trimmingCharacters(in: .whitespacesAndNewlines) }
            .first { !$0.isEmpty }
    }

    /// The set after this one and the rest between them, for the card over the button.
    var following: (item: StageSet, rest: Int?)? {
        guard let next = nextSet else { return nil }
        let settings = interactor.workoutSettings
        let rest = settings.useRestTimers ? restAfterLogging(next.set, in: next.exercise) : nil
        guard let after = ActiveWorkout.setAfter(next.set.id, in: workoutSession.exercises),
              let item = stageSet(after.setId, in: after.exerciseId) else { return nil }
        return (item, rest)
    }

    /// "set 3", "the right", "B, with no rest", "Lat Pulldown": what follows, in the card's words.
    func followingText(_ item: StageSet) -> String {
        guard let next = nextSet else { return "" }
        if item.exercise.id != next.exercise.id {
            let members = openMembers
            if members.contains(where: { $0.id == item.exercise.id }), let letter = ActiveWorkout.memberLetter(of: item.exercise, in: members) {
                return "\(letter), \(item.exercise.name)"
            }
            return item.exercise.name
        }
        if item.set.side == .right, next.set.side == .left, !item.set.isSubSet { return String(localized: "the right") }
        switch item.set.subSetKind {
        case .drop: return String(localized: "a drop")
        case .mini: return item.set.kind.pieceName?.localizedLowercase ?? String(localized: "a mini-set")
        case nil: break
        }
        if item.set.isWarmup { return String(localized: "a warm-up") }
        return String(localized: "set \(item.exercise.workingSetNumber(for: item.set))")
    }

    /// "60 kg × 10", with the pin or plates that make it left to the picture.
    func figuresText(_ item: StageSet) -> String {
        let units = units(for: item.exercise)
        return ActiveWorkout.figures(
            of: item.set,
            trackingMode: item.exercise.trackingMode,
            unit: units.weightUnit,
            distanceUnit: units.distanceUnit,
            showsBodyweight: false
        ) ?? String(localized: "Set \(item.exercise.workingSetNumber(for: item.set))")
    }

    var setsLeft: Int { ActiveWorkout.setsLeft(in: workoutSession.exercises) }

    /// "about 28 min".
    var minutesLeftText: String {
        let minutes = max(1, Int((Double(setsLeft) * TodaysWorkoutCardPresenter.minutesPerWorkingSet).rounded()))
        return String(localized: "about \(minutes) min")
    }

    // MARK: - All of them

    var listItems: [TrackerExerciseList.Item] {
        let blocks = blockOrder
        return workoutSession.exercises.map { exercise in
            let block = blocks.firstIndex { $0.contains(exercise.id) } ?? 0
            let members = ActiveWorkout.supersetBlock(containing: exercise.id, in: workoutSession.exercises) ?? []
            let set = ActiveWorkout.currentSet(in: exercise) ?? exercise.workingSets.last
            return TrackerExerciseList.Item(
                id: exercise.id,
                name: exercise.name,
                imageName: exercise.imageName,
                exerciseId: exercise.templateId,
                figure: set.map { figuresText(StageSet(exercise: exercise, set: $0)) } ?? "",
                sets: exercise.workingSetCount,
                logged: exercise.loggedSetCount,
                letter: members.count > 1 ? ActiveWorkout.memberLetter(of: exercise, in: members) : nil,
                block: block,
                blocks: blocks.count
            )
        }
    }

    func onListItemMoved(_ item: TrackerExerciseList.Item, _ move: TrackerExerciseList.Move) {
        guard blockOrder.indices.contains(item.block), let blockId = blockOrder[item.block].first else { return }
        switch move {
        case .next: onDoNextPressed(item.id)
        case .last: onDoLaterPressed(item.id)
        case .earlier: onStripItemMoved(blockId, toBlockIndex: item.block - 1)
        case .later: onStripItemMoved(blockId, toBlockIndex: item.block + 1)
        }
    }

    /// One exercise dragged onto another takes its place, with its superset partners.
    func onListItemDropped(_ id: String, on target: TrackerExerciseList.Item) {
        guard let blockId = blockOrder.first(where: { $0.contains(id) })?.first else { return }
        onStripItemMoved(blockId, toBlockIndex: target.block)
    }

    /// Each exercise by its heaviest set, once all are done.
    var doneExercises: [DoneExercise] {
        workoutSession.exercises.compactMap { exercise in
            let best = exercise.loggedWorkingSets.max(by: ActiveWorkout.isLighter)
            guard let best else { return nil }
            return DoneExercise(
                id: exercise.id,
                name: exercise.name,
                imageName: exercise.imageName,
                exerciseId: exercise.templateId,
                figure: figuresText(StageSet(exercise: exercise, set: best))
            )
        }
    }

    var loggedSets: Int { workoutSession.exercises.reduce(0) { $0 + $1.loggedSetCount } }

    /// Exercises with sets left, and how many, for the finish sheet.
    var unfinished: [UnfinishedExercise] {
        workoutSession.exercises.compactMap { exercise in
            let left = ActiveWorkout.setsLeft(in: [exercise])
            return left > 0 ? UnfinishedExercise(exercise: exercise, sets: left) : nil
        }
    }
}

struct UnfinishedExercise: Identifiable, Equatable {
    let exercise: WorkoutExerciseModel
    let sets: Int

    var id: String { exercise.id }
}
