//
//  WorkoutTrackerPresenter+Sets.swift
//  Compound
//
//  Adding to an exercise, how its weight goes on, and the exercises a workout with none can start on.
//

import SwiftUI

extension WorkoutTrackerPresenter {

    // MARK: - Adding

    /// The set a drop or mini-set goes under: the one just logged while its rest runs, else the next.
    var setToExtend: StageSet? {
        if moment == .between, let last = lastLogged, last.exercise.id == currentExercise?.id, !last.set.isWarmup {
            guard let parentId = last.set.parentSetId else { return last }
            return stageSet(parentId, in: last.exercise.id)
        }
        guard let next = nextSet, next.exercise.id == currentExercise?.id, !next.set.isWarmup else { return nil }
        return next.set.parentSetId.flatMap { stageSet($0, in: next.exercise.id) } ?? next
    }

    /// One more set like the last, or one more round of a superset, opened at once.
    func onAddSetPressed() {
        stage.isAdjusting = true
        let members = openMembers
        guard members.count < 2 else { return onAddRoundPressed(members.map(\.id)) }
        guard let exercise = currentExercise, let userId = interactor.currentUser?.userId else { return }
        replaceExercise(exercise.addingSet(authorId: userId))
        interactor.playHaptic(option: .selection)
    }

    /// One warm-up before the working sets, at the weight and reps the app's own warm-ups use.
    func onAddWarmupPressed() {
        guard var exercise = currentExercise, let userId = interactor.currentUser?.userId else { return }
        let working = exercise.sets.first { !$0.isWarmup && $0.completedAt == nil } ?? exercise.workingSets.first
        guard var warmup = WorkoutSessionModel.generateWarmupSets(
            trackingMode: exercise.trackingMode,
            authorId: userId,
            workingWeightKg: working?.weightKg,
            workingReps: working?.reps,
            setTargets: exercise.setTargets,
            exercise: exercise.libraryModel(in: interactor.allExercises),
            gymProfile: interactor.workoutGymProfile,
            weightUnit: units(for: exercise).weightUnit,
            resistanceEquipment: exercise.activeVariation?.resistanceEquipment,
            count: 1
        ).first else { return }
        warmup.machineBaseKg = working?.machineBaseKg
        let position = exercise.sets.lastIndex { $0.isWarmup }.map { $0 + 1 } ?? 0
        exercise.sets.insert(warmup, at: position)
        for index in exercise.sets.indices { exercise.sets[index].index = index + 1 }
        replaceExercise(exercise)
        interactor.playHaptic(option: .selection)
    }

    var canAddWarmup: Bool {
        guard let mode = currentExercise?.trackingMode else { return false }
        return mode == .weightReps || mode == .repsOnly
    }

    /// Ends a run of mini-sets: those not done go.
    func onLastMiniPressed() {
        guard let next = nextSet, let parentId = next.set.parentSetId else { return }
        var exercise = next.exercise
        exercise.sets.removeAll { $0.parentSetId == parentId && $0.completedAt == nil }
        interactor.playHaptic(option: .selection)
        replaceExercise(exercise)
    }

    /// The set and its mini-sets so far: "25 reps so far".
    var repsSoFar: Int? {
        guard let next = nextSet, next.set.subSetKind == .mini, let parentId = next.set.parentSetId else { return nil }
        let done = next.exercise.sets.filter { ($0.id == parentId || $0.parentSetId == parentId) && $0.completedAt != nil }
        let reps = done.compactMap(\.reps).reduce(0, +)
        return reps > 0 ? reps : nil
    }

    // MARK: - How the weight goes on

    /// The plates on each sleeve for a set, and the words for it: "20 a side", "Pin 11".
    func loading(for item: StageSet) -> StageLoading? {
        let fields = SetKeyboardField.fields(for: item.set, trackingMode: item.exercise.trackingMode)
        guard fields.contains(.weight), let weightKg = item.set.weightKg else { return nil }
        let unit = units(for: item.exercise).weightUnit
        let step = weightStep(for: item.exercise)
        let total = UnitConversion.convertWeight(weightKg, to: unit).roundedToThousandths
        if step.isPlateLoaded, let bar = step.baseWeight {
            guard case .loadable(let perSide) = PlateCalculator.load(total: total, bar: bar, plates: step.plates, sleeves: step.sleeves) else { return nil }
            let side = WeightStepper.format(perSide.reduce(0, +).roundedToThousandths)
            let text = perSide.isEmpty
                ? String(localized: "nothing on it")
                : step.sleeves == 1 ? String(localized: "\(side) of plates") : String(localized: "\(side) a side")
            return StageLoading(text: text, plates: perSide, isPlates: true)
        }
        return step.stackText(total: total, unit: unit).map { StageLoading(text: $0, plates: [], isPlates: false) }
    }

    // MARK: - A workout with nothing in it

    /// The exercises done most in the last sessions, with the best of the last time.
    var usualExercises: [UsualExercise] {
        let sessions = interactor.workoutSessions.filter { $0.endedAt != nil }.sorted { $0.dateCreated > $1.dateCreated }.prefix(30)
        var counts: [String: Int] = [:]
        var latest: [String: WorkoutExerciseModel] = [:]
        for exercise in sessions.flatMap(\.exercises) where !exercise.loggedWorkingSets.isEmpty {
            counts[exercise.templateId, default: 0] += 1
            if latest[exercise.templateId] == nil { latest[exercise.templateId] = exercise }
        }
        let library = interactor.allExercises
        return counts.sorted { ($0.value, $1.key) > ($1.value, $0.key) }.compactMap { templateId, _ in
            guard let model = library.first(where: { $0.id == templateId }), let last = latest[templateId],
                  let set = last.loggedWorkingSets.max(by: { ($0.weightKg ?? 0, $0.reps ?? 0) < ($1.weightKg ?? 0, $1.reps ?? 0) })
            else { return nil }
            return UsualExercise(model: model, last: self.figuresText(StageSet(exercise: last, set: set)))
        }.prefix(4).map { $0 }
    }

    func onUsualExercisePressed(_ usual: UsualExercise) {
        pendingSelectedTemplates = [WorkoutTemplateExercise(
            exercise: usual.model,
            setTargets: (1...3).map(SetTarget.standard(setNumber:)),
            setRestTimers: false
        )]
        addSelectedExercises()
    }
}

/// How a weight is made up.
struct StageLoading: Equatable {
    let text: String
    /// One sleeve's plates, heaviest first.
    let plates: [Double]
    let isPlates: Bool
}

struct UsualExercise: Identifiable, Equatable {
    let model: ExerciseModel
    let last: String

    var id: String { model.id }
}
