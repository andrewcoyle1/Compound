//
//  WorkoutTrackerPresenter+Unloadable.swift
//  Compound
//
//  A weight the gym can't make: said once it is typed, with the nearest it can and the plate that
//  would do it.
//

import SwiftUI

extension WorkoutTrackerPresenter {

    /// Held back while the weight is still being typed, and for a set already lifted.
    var unloadable: UnloadableWeight? {
        guard stage.typing == nil, stage.fixing?.isLogged != true,
              let item = figureSet, let weightKg = item.set.weightKg, let gym = interactor.workoutGymProfile else { return nil }
        let unit = units(for: item.exercise).weightUnit
        return UnloadableWeight(
            total: UnitConversion.convertWeight(weightKg, to: unit).roundedToThousandths,
            step: weightStep(for: item.exercise),
            equipment: equipment(of: item.exercise),
            gym: gym,
            unit: unit
        )
    }

    /// A machine that is out of order here: every workout at this gym takes the other until it is back.
    func keepRepair(of exercise: WorkoutExerciseModel, with replacement: ExerciseModel, for length: RepairLength, now: Date = Date()) {
        guard let gym = interactor.workoutGymProfile else { return }
        interactor.keepStandIns([.repair(of: exercise.templateId, with: replacement.id, gymId: gym.id, isTodayOnly: length == .today, now: now)])
    }

    var workoutGymName: String? { interactor.workoutGymProfile?.name }

    private func equipment(of exercise: WorkoutExerciseModel) -> [EquipmentRef] {
        let variation = exercise.equipmentVariations.first { $0.id == exercise.chosenVariationId } ?? exercise.equipmentVariations.first
        return variation?.resistanceEquipment ?? []
    }

    /// "81 kg", less a machine's own weight where that is left out, as the figure above reads.
    func loadText(_ total: Double) -> String {
        guard let item = figureSet else { return "" }
        let unit = units(for: item.exercise).weightUnit
        let base = item.set.machineBaseKg.map { UnitConversion.convertWeight($0, to: unit) } ?? 0
        return GymEquipmentFormat.weight(total - base, unit)
    }

    func onLoadablePressed(_ total: Double) {
        guard let item = figureSet else { return }
        let base = item.set.machineBaseKg.map { UnitConversion.convertWeight($0, to: units(for: item.exercise).weightUnit) } ?? 0
        interactor.playHaptic(option: .selection)
        setFigure(.weight, to: total - base)
        commitPendingEdit()
    }

    /// "I have a 0.5 plate": it goes on the gym's rack, and the weight stays as it was typed.
    func onAddMissingPressed(_ draft: RackDraft) {
        guard let old = interactor.workoutGymProfile else { return }
        let gym = old.adding(draft)
        interactor.playHaptic(option: .success)
        interactor.trackEvent(event: Event.rackItemAdded)
        Task {
            do {
                try await interactor.saveWorkoutGymProfile(gym)
            } catch {
                interactor.playHaptic(option: .error)
                router.showAlert(error: error)
            }
        }
    }
}

private extension GymProfileModel {
    func adding(_ draft: RackDraft) -> GymProfileModel {
        var gym = self
        gym.putOnRack(draft)
        return gym
    }
}
