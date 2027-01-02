//
//  WorkoutTrackerPresenter+Warmups.swift
//  Compound
//
//  The warm-ups the app put there, worked out again when what comes before an exercise changes: done later,
//  skipped, swapped or opened early. Warm-ups somebody has started or changed, and a plan's own number, are
//  left alone. The rule is `WarmMuscles`.
//

import Foundation

extension WorkoutTrackerPresenter {

    // MARK: - What the app put there

    /// Noted once, as the workout first opens, before anybody can change a warm-up.
    func captureAutoWarmups() {
        guard autoWarmups == nil else { return }
        var noted: [String: AutoWarmups] = [:]
        // A ten-minute workout keeps the warm-ups it was built with.
        if interactor.workoutSettings.addSmartWarmUps, workoutSession.isShort != true {
            for exercise in workoutSession.exercises where hasAutomaticWarmups(exercise) {
                noted[exercise.id] = AutoWarmups(
                    warmedBy: warmedBy(exercise),
                    sets: exercise.warmups.map(AutoWarmups.Mark.init),
                    fullCount: coldWarmups(for: exercise).count
                )
            }
        }
        autoWarmups = noted
    }

    /// The plan is known and leaves the number of warm-ups to the app.
    private func hasAutomaticWarmups(_ exercise: WorkoutExerciseModel) -> Bool {
        planSlot(of: exercise).map { $0.warmupSetCount == nil } ?? false
    }

    /// The plan's own line for an exercise, from the template or the mesocycle's day it came from.
    func planSlot(of exercise: WorkoutExerciseModel) -> WorkoutTemplateExercise? {
        guard let planId = workoutSession.workoutTemplateId, let slotId = exercise.planSlotId else { return nil }
        let day = interactor.mesocycles
            .first { $0.id == workoutSession.mesocycleId }?
            .workoutTemplates.first { $0.id == planId }
        return (day ?? interactor.getWorkoutTemplate(id: planId))?.exercises.first { $0.id == slotId }
    }

    // MARK: - Working them out again

    /// Follows what was really done. Changes an exercise's warm-ups only when its muscles turn from cold to
    /// warm or back.
    func refreshAutoWarmups() {
        guard interactor.workoutSettings.addSmartWarmUps, var noted = autoWarmups, !noted.isEmpty else { return }
        var exercises = workoutSession.exercises
        for index in exercises.indices {
            let exercise = exercises[index]
            guard let before = noted[exercise.id], before.isUntouched(in: exercise) else { continue }
            let warmedBy = warmedBy(exercise)
            guard warmedBy != before.warmedBy else { continue }
            if warmedBy.isEmpty != before.warmedBy.isEmpty {
                let warmups = warmedBy.isEmpty ? coldWarmups(for: exercise) : warmWarmups(of: exercise)
                exercises[index].sets = (warmups + exercise.sets.filter { !$0.isWarmup }).renumbered
            }
            noted[exercise.id] = AutoWarmups(
                warmedBy: warmedBy,
                sets: exercises[index].warmups.map(AutoWarmups.Mark.init),
                fullCount: before.fullCount
            )
        }
        guard noted != autoWarmups else { return }
        autoWarmups = noted
        guard exercises != workoutSession.exercises else { return }
        // The screen's own change: nothing to undo or to put back.
        isProcessingUpdateSet = true
        workoutSession.updateExercises(exercises)
        isProcessingUpdateSet = false
    }

    private func warmWarmups(of exercise: WorkoutExerciseModel) -> [WorkoutSetModel] {
        WarmMuscles.keepingHeaviest(
            of: exercise.warmups,
            workingReps: firstWorkingSet(of: exercise)?.reps,
            type: exercise.libraryModel(in: interactor.allExercises)?.type
        )
    }

    /// The exercises that have warmed all of this one's main muscles by the time it is done, in workout order.
    /// Ones still to do count while they come first, but not once this one is open: it is being done now.
    func warmedBy(_ exercise: WorkoutExerciseModel) -> [String] {
        let library = interactor.allExercises
        guard let muscles = exercise.libraryModel(in: library)?.mainMuscles,
              let place = workoutSession.exercises.firstIndex(where: { $0.id == exercise.id }) else { return [] }
        let isOpen = exercise.id == currentExercise?.id
        let others = workoutSession.exercises.enumerated().filter { _, other in
            // A superset's warm-ups all come before its first round.
            other.id != exercise.id && (exercise.supersetGroupId == nil || other.supersetGroupId != exercise.supersetGroupId)
        }
        return WarmMuscles.warmedBy(muscles, earlier: others.map { index, other in
            let isStillToCome = !isOpen && index < place && other.sets.contains { !$0.isWarmup && $0.completedAt == nil }
            return WarmMuscles.Earlier(
                name: other.name,
                mainMuscles: other.libraryModel(in: library)?.mainMuscles ?? [],
                hasWorkingSet: !other.loggedWorkingSets.isEmpty || isStillToCome
            )
        })
    }

    // MARK: - The ramp

    /// The set an exercise's warm-ups lead up to: its next working set, else its first.
    func firstWorkingSet(of exercise: WorkoutExerciseModel) -> WorkoutSetModel? {
        exercise.sets.first { !$0.isWarmup && $0.completedAt == nil } ?? exercise.workingSets.first
    }

    /// The whole ramp, as if nothing were warm. `count` is the plan's, or `nil` for the app's own.
    func coldWarmups(for exercise: WorkoutExerciseModel, count: Int? = nil) -> [WorkoutSetModel] {
        guard let authorId = interactor.currentUser?.userId else { return [] }
        let working = firstWorkingSet(of: exercise)
        return WorkoutSessionModel.generateWarmupSets(
            trackingMode: exercise.trackingMode,
            authorId: authorId,
            workingWeightKg: working?.weightKg,
            workingReps: working?.reps,
            setTargets: exercise.setTargets,
            exercise: exercise.libraryModel(in: interactor.allExercises),
            gymProfile: interactor.workoutGymProfile,
            weightUnit: units(for: exercise).weightUnit,
            resistanceEquipment: exercise.activeVariation?.resistanceEquipment,
            count: count
        ).map { warmup in
            var warmup = warmup
            warmup.machineBaseKg = working?.machineBaseKg
            warmup.level = WorkoutSetModel.warmupLevel(before: working?.level)
            return warmup
        }
    }

    // MARK: - Why there are fewer

    /// Said under the figures while the exercise hasn't been started.
    var warmNote: WarmNote? {
        guard stage.fixing == nil, let exercise = figureSet?.exercise, let noted = autoWarmups?[exercise.id],
              !noted.warmedBy.isEmpty, noted.isUntouched(in: exercise), noted.sets.count < noted.fullCount else { return nil }
        return warmNote(for: exercise, warmedBy: noted.warmedBy, count: noted.sets.count)
    }

    func warmNote(for exercise: WorkoutExerciseModel, warmedBy: [String], count: Int) -> WarmNote {
        let muscles = exercise.libraryModel(in: interactor.allExercises)?.mainMuscles ?? []
        return WarmNote(
            muscles: muscles.map(\.name.localizedLowercase).sorted().formatted(.list(type: .and)),
            exercises: warmedBy.formatted(.list(type: .and)),
            count: count
        )
    }
}

/// An exercise whose muscles are warm already, and the warm-ups it needs then.
struct WarmNote: Equatable {
    /// "chest and triceps".
    let muscles: String
    /// "Bench Press".
    let exercises: String
    /// None, one or two.
    let count: Int

    var title: String { String(localized: "You’ve warmed up your \(muscles) with \(exercises)") }
}
