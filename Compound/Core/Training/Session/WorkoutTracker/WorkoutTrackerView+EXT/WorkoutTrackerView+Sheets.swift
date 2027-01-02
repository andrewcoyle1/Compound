//
//  WorkoutTrackerView+Sheets.swift
//  Compound
//
//  What the workout's sheets hold and do, and the actions an exercise and a set share with the
//  finished workout's editor.
//

import SwiftUI

extension WorkoutTrackerView {

    @ViewBuilder
    func sheetContent(_ sheet: TrackerStage.Sheet) -> some View {
        switch sheet {
        case .add: addSheet
        case .warmUp: warmupSheet
        case .more: moreSheet
        case .finish:
            FinishSheet(
                unfinished: presenter.unfinished,
                onFinish: { close { presenter.onFinishNowPressed() } },
                onKeepGoing: { close() }
            )
        case .stillTraining(let lastSet):
            StillTrainingSheet(
                lastSet: lastSet,
                onFinish: { close { presenter.onFinishAtLastSetPressed() } },
                onKeepGoing: { close() }
            )
        case .swap: swapSheet
        case .move(let setId):
            if let fixing = presenter.stage.fixing, let item = presenter.stageSet(setId, in: fixing.exerciseId) {
                MoveSetSheet(figure: presenter.figuresText(item), targets: moveTargets(for: fixing)) { target in
                    close { presenter.onMoveSet(setId, to: target) }
                }
            }
        }
    }

    /// Puts the sheet away, then does what was chosen on it.
    private func close(then action: (@MainActor () -> Void)? = nil) {
        afterSheet = action
        presenter.stage.sheet = nil
    }

    // MARK: - Add

    @ViewBuilder
    private var addSheet: some View {
        if let exercise = presenter.currentExercise {
            let extended = presenter.setToExtend
            let next = presenter.nextSet.flatMap { $0.exercise.id == exercise.id && !$0.set.isWarmup && !$0.set.isSubSet ? $0 : nil }
            let last = exercise.sets.last { !$0.isSubSet && !$0.isWarmup }
            AddSetSheet(
                exerciseName: exercise.name,
                last: last.map { presenter.figuresText(StageSet(exercise: exercise, set: $0)) },
                canAddWarmup: presenter.canAddWarmup,
                extended: extended.map { String(localized: "after set \($0.exercise.workingSetNumber(for: $0.set))") },
                isToFailure: next?.set.kind == .amrap,
                isSplit: exercise.isPerSide ? exercise.isSplit : nil,
                kindTitle: next.map { String(localized: "Set \($0.exercise.workingSetNumber(for: $0.set)) is") },
                kind: next?.set.kind ?? .standard,
                onChoice: { choice in close { add(choice, to: exercise.id, extended: extended, next: next) } },
                onKind: { kind in if let next { close { setKind(kind, of: next) } } }
            )
        }
    }

    @ViewBuilder
    private var warmupSheet: some View {
        if let content = presenter.warmupSheet {
            WarmupSheet(
                content: content,
                onPick: presenter.onWarmupPicked,
                onChange: presenter.onWarmupChangePressed,
                onStep: presenter.onWarmupStepped,
                onAdd: { close { presenter.onAddWarmupsPressed() } },
                onEmpty: { close { presenter.onEmptyWarmupPressed() } },
                onPickWeight: { close { presenter.onPickWarmupWeightPressed() } },
                onClose: { close() }
            )
        }
    }

    private func add(_ choice: AddSetSheet.Choice, to exerciseId: String, extended: StageSet?, next: StageSet?) {
        guard let exercise = binding(for: exerciseId) else { return }
        switch choice {
        case .set: presenter.onAddSetPressed()
        case .warmup: presenter.onWarmupPressed()
        case .drop: if let extended { setActions.addSubSet(.drop, to: extended.set.id, exercise: exercise) }
        case .mini: if let extended { setActions.addSubSet(.mini, to: extended.set.id, exercise: exercise) }
        case .toFailure: if let next { setKind(next.set.kind == .amrap ? .standard : .amrap, of: next) }
        case .sides: exerciseActions.onSplitSidesPressed(exercise)
        }
    }

    private func setKind(_ kind: SetKind, of item: StageSet) {
        guard let exercise = binding(for: item.exercise.id) else { return }
        let name = ActiveWorkout.tileName(of: item.set, in: item.exercise, members: [item.exercise])
        setActions.onSetTypeSelected(.kind(kind), setId: item.set.id, setName: name, exercise: exercise)
    }

    // MARK: - More

    private var moreSheet: some View {
        MoreSheet(
            exerciseName: presenter.moment == .empty ? nil : presenter.currentExercise?.name,
            exerciseTiles: presenter.currentExercise.map(exerciseTiles) ?? [],
            workoutTiles: workoutTiles,
            isPaused: !presenter.isActive,
            isInSuperset: presenter.currentExercise?.supersetGroupId != nil,
            onChoice: { choice in close { perform(choice) } }
        )
    }

    private func exerciseTiles(for exercise: WorkoutExerciseModel) -> [MoreSheet.Tile] {
        let units = presenter.units(for: exercise)
        let rest = presenter.following?.rest
        var tiles = [MoreSheet.Tile(choice: .swap)]
        // The largest text has no row of sets, and no + at the end of it.
        if dynamicTypeSize.isAccessibilitySize { tiles.insert(MoreSheet.Tile(choice: .addSet), at: 0) }
        if presenter.canDoLater(exercise) { tiles.append(MoreSheet.Tile(choice: .doLater)) }
        tiles.append(MoreSheet.Tile(choice: .superset))
        if presenter.figureSet.flatMap(presenter.loading)?.isPlates == true { tiles.append(MoreSheet.Tile(choice: .plates)) }
        tiles += [
            MoreSheet.Tile(choice: .equipment),
            MoreSheet.Tile(choice: .note, detail: exercise.notes),
            MoreSheet.Tile(choice: .targets, detail: targetText(for: exercise)),
            MoreSheet.Tile(choice: .rest, detail: rest.map { Format.duration(TimeInterval($0)) })
        ]
        switch exercise.trackingMode {
        case .weightReps: tiles.append(MoreSheet.Tile(choice: .units, detail: units.weightUnit.abbreviation))
        case .distanceTime: tiles.append(MoreSheet.Tile(choice: .units, detail: units.distanceUnit.abbreviation))
        case .repsOnly, .timeOnly: break
        }
        if exerciseActions.watchURL(for: exercise) != nil { tiles.append(MoreSheet.Tile(choice: .video)) }
        return tiles + [MoreSheet.Tile(choice: .exerciseSettings)]
    }

    private func targetText(for exercise: WorkoutExerciseModel) -> String? {
        guard let target = exercise.setTargets.first, let low = target.minReps ?? target.maxReps else { return nil }
        guard let high = target.maxReps, high != low else { return "\(low)" }
        return String(localized: "\(low) to \(high)")
    }

    private var workoutTiles: [MoreSheet.Tile] {
        var tiles = [MoreSheet.Tile(choice: .pause)]
        if presenter.hasGymProfile { tiles.append(MoreSheet.Tile(choice: .gym)) }
        tiles += [MoreSheet.Tile(choice: .workoutNote), MoreSheet.Tile(choice: .workoutSettings)]
        if presenter.moment != .empty { tiles.append(MoreSheet.Tile(choice: .finish)) }
        return tiles
    }

    private func perform(_ choice: MoreSheet.Choice) {
        switch choice {
        case .pause: presenter.onPauseResumePressed()
        case .gym: presenter.onGymProfilePressed()
        case .workoutNote: presenter.onWorkoutNotesPressed()
        case .workoutSettings: presenter.onWorkoutSettingsPressed()
        case .finish: presenter.onFinishPressed()
        case .discard: presenter.onDiscardWorkoutPressed()
        default:
            guard let current = presenter.currentExercise, let exercise = binding(for: current.id) else { return }
            perform(choice, on: current, exercise)
        }
    }

    private func perform(_ choice: MoreSheet.Choice, on current: WorkoutExerciseModel, _ exercise: Binding<WorkoutExerciseModel>) {
        switch choice {
        case .addSet: presenter.stage.sheet = .add
        case .swap: presenter.stage.sheet = .swap
        case .doLater: presenter.onDoLaterPressed(current.id)
        case .superset:
            exerciseActions.onSupersetPressed(exercise: exercise, allWorkoutExercises: presenter.workoutSession.exercises) { id, groupId in
                presenter.setSupersetGroupId(groupId, forExerciseId: id)
            }
        case .plates: if let item = presenter.figureSet { openPlates(for: item) }
        default: edit(choice, on: current, exercise)
        }
    }

    private func edit(_ choice: MoreSheet.Choice, on current: WorkoutExerciseModel, _ exercise: Binding<WorkoutExerciseModel>) {
        switch choice {
        case .equipment: exerciseActions.onExerciseEquipmentPressed(exercise)
        case .note: exerciseActions.openNotes(for: delegate(for: exercise))
        case .targets: exerciseActions.onTargetsPressed(exercise)
        case .rest: changeRest()
        case .units: changeUnit(of: current, exercise)
        case .video: if let url = exerciseActions.watchURL(for: current) { exerciseActions.onWatchPressed(url, open: openURL) }
        case .exerciseSettings: exerciseActions.onExerciseSettingsPressed(exercise: current)
        default: break
        }
    }

    /// The rest after the next set, set by hand.
    private func changeRest() {
        guard let next = presenter.nextSet else { return }
        setActions.onRestPickerRequested(
            exercise: next.exercise,
            setId: next.set.id,
            customRestSeconds: presenter.customRestSeconds[next.set.id],
            onChange: { setId, seconds in presenter.onCustomRestChanged(setId: setId, seconds: seconds) }
        )
    }

    private func changeUnit(of current: WorkoutExerciseModel, _ exercise: Binding<WorkoutExerciseModel>) {
        let units = presenter.units(for: current)
        if current.trackingMode == .distanceTime {
            exerciseActions.promptDistanceUnitChange(units.distanceUnit == .meters ? .miles : .meters, for: exercise)
        } else {
            exerciseActions.promptWeightUnitChange(units.weightUnit == .kilograms ? .pounds : .kilograms, for: exercise)
        }
    }

    // MARK: - An exercise and a set

    /// By id, not index: see `replaceExercise`.
    func binding(for exerciseId: String) -> Binding<WorkoutExerciseModel>? {
        guard let current = presenter.workoutSession.exercises.first(where: { $0.id == exerciseId }) else { return nil }
        return Binding(
            get: { presenter.workoutSession.exercises.first { $0.id == exerciseId } ?? current },
            set: { presenter.replaceExercise($0) }
        )
    }

    private func delegate(for exercise: Binding<WorkoutExerciseModel>) -> ExerciseTrackerDelegate {
        let current = exercise.wrappedValue
        let exerciseId = current.id
        var onUpdateMesocycleNote: (@MainActor (String) -> Void)?
        if presenter.canEditMesocycleNote(current) {
            onUpdateMesocycleNote = { presenter.updateMesocycleNote($0, exerciseId: exerciseId) }
        }
        return ExerciseTrackerDelegate(
            exercise: exercise,
            lastExercise: presenter.previousExercise(for: current),
            allWorkoutExercises: presenter.workoutSession.exercises,
            previousNote: presenter.previousNote(for: current),
            onUpdateNote: { note in presenter.updateExerciseNotes(note, exerciseId: exerciseId) },
            onUpdateMesocycleNote: onUpdateMesocycleNote
        )
    }

    @ViewBuilder
    private var swapSheet: some View {
        if let exercise = presenter.currentExercise {
            SwapSheet(
                exerciseName: exercise.name,
                setsLeft: ActiveWorkout.setsLeft(in: [exercise]),
                keptSets: exercise.loggedSetCount,
                choices: presenter.swapChoices(for: exercise),
                gymName: presenter.workoutGymName,
                onSwap: { model, repair in
                    close {
                        if let repair { presenter.keepRepair(of: exercise, with: model, for: repair) }
                        presenter.insertSwappedExercise(after: exercise.id, new: model)
                    }
                },
                onSearch: { close { searchForSwap() } }
            )
        }
    }

    private func searchForSwap() {
        guard let id = presenter.currentExercise?.id, let exercise = binding(for: id) else { return }
        exerciseActions.onSwapPressed(exercise) { replacement in
            presenter.insertSwappedExercise(after: id, new: replacement)
        }
    }

    func confirmDelete(_ exerciseId: String) {
        guard let exercise = binding(for: exerciseId) else { return }
        exerciseActions.deleteExercise(exercise) { presenter.deleteExercise(exerciseId) }
    }

    func openPlates(for item: StageSet) {
        guard let exercise = binding(for: item.exercise.id) else { return }
        setActions.openPlateCalculator(for: delegate(for: exercise).rowDelegate(for: item.set, showAutoRanges: false))
    }

    func deleteSet(_ fixing: TrackerStage.Fix) {
        guard let item = presenter.stageSet(fixing.draft.id, in: fixing.exerciseId), let exercise = binding(for: fixing.exerciseId) else { return }
        let name = ActiveWorkout.tileName(of: item.set, in: item.exercise, members: [item.exercise])
        setActions.onDeleteSetPressed(setId: item.set.id, setName: name, exercise: exercise)
    }

    /// The exercises a logged set could have been meant for.
    func moveTargets(for fixing: TrackerStage.Fix) -> [WorkoutExerciseModel] {
        guard let exercise = presenter.workoutSession.exercises.first(where: { $0.id == fixing.exerciseId }), !fixing.draft.isSubSet else { return [] }
        return presenter.workoutSession.exercises.filter { ActiveWorkout.canTakeSet(from: exercise, $0) }
    }
}
