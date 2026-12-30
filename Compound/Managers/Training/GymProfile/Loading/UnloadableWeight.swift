//
//  UnloadableWeight.swift
//  Compound
//
//  A weight the gym's equipment can't make: the nearest ones it can, and the one plate or dumbbell
//  that would do it. Pure.
//

import Foundation

struct UnloadableWeight: Equatable {
    /// All of it, machine and bar included, in the unit shown.
    let total: Double
    let below: Double?
    let above: Double?
    /// What the gym would need to make it.
    let missing: RackDraft?

    /// `nil` when `total` can be loaded, or nothing limits it. Someone can type any figure, so a
    /// weight converted from the other unit is allowed to be a little off.
    init?(total: Double, step: WeightStep, equipment refs: [EquipmentRef], gym: GymProfileModel, unit: ExerciseWeightUnit) {
        guard step.constrainsWeight, !step.isAssisted, total > 0, step.kind != .bands else { return nil }
        let below: Double?
        let above: Double?
        if step.isPlateLoaded, let base = step.baseWeight {
            guard case let .notLoadable(lower, upper) = PlateCalculator.load(total: total, bar: base, plates: step.plates, sleeves: step.sleeves) else { return nil }
            below = lower
            above = upper
        } else {
            guard abs(step.nearest(to: total) - total) > Self.slack else { return nil }
            let lower = step.previous(before: total)
            let upper = step.next(after: total)
            below = lower.flatMap { $0 < total ? $0 : nil }
            above = upper.flatMap { $0 > total ? $0 : nil }
        }
        let gaps = [below, above].compactMap { $0.map { abs($0 - total) } }
        // Neither side: the gym has no plates at all, which this can't put right.
        guard let nearest = gaps.min(), nearest > Self.slack else { return nil }
        self.total = total
        self.below = below
        self.above = above
        missing = Self.piece(for: total, over: below, step: step, refs: refs, unit: unit).flatMap { Self.isMissing($0, in: gym) ? $0 : nil }
    }

    private static let slack = 0.05
    /// The smallest plate there is to add, and what every plate is a multiple of.
    private static let smallestPlate = 0.25

    /// The plate, one on each sleeve, or the dumbbell that makes `total`.
    private static func piece(for total: Double, over below: Double?, step: WeightStep, refs: [EquipmentRef], unit: ExerciseWeightUnit) -> RackDraft? {
        if step.isPlateLoaded {
            guard let below else { return nil }
            return RackDraft(kind: .plate, weight: ((total - below) / Double(step.sleeves) * 1000).rounded() / 1000, unit: unit)
        }
        let isDumbbell = refs.contains { $0.kind == .freeWeight && $0.equipmentId == GymProfileModel.dumbbellsId }
        return isDumbbell ? RackDraft(kind: .dumbbell, weight: total, unit: unit) : nil
    }

    /// One there could be, that this gym doesn't have.
    private static func isMissing(_ draft: RackDraft, in gym: GymProfileModel) -> Bool {
        let pieces = draft.weight / smallestPlate
        guard pieces.rounded() >= 1, abs(pieces - pieces.rounded()) < WeightStep.epsilon, gym.rackItem(like: draft) == nil else { return false }
        // Sets use only what is marked in their own unit once there is any, so a first one would push
        // out all the rest.
        return gym.rack(draft.kind, unit: draft.unit).contains { $0.unit == draft.unit }
    }
}
