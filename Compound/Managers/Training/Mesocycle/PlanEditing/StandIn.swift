//
//  StandIn.swift
//  Compound
//
//  One exercise doing another's job for a while: at one gym, in one round of a plan, or until a machine
//  is mended. Kept on this iPhone. The plan never changes, so nothing has to be put back.
//

import Foundation

struct StandIn: Codable, Sendable, Identifiable, Equatable {

    var id = UUID().uuidString
    /// The exercise it stands in for.
    let exerciseId: String
    let replacementId: String
    /// Only in this plan; nil in any workout.
    var planId: String?
    /// Only in this place of the plan.
    var slotId: String?
    /// Only in this round, from 1.
    var round: Int?
    /// Only at this gym.
    var gymId: String?
    /// Over from then on.
    var until: Date?
    /// When to ask whether it is still needed.
    var asksAt: Date?
    var madeAt = Date()

    /// A machine that is out of order at a gym: for the rest of today, or until they say it is back.
    static func repair(
        of exerciseId: String, with replacementId: String, gymId: String, isTodayOnly: Bool, now: Date, calendar: Calendar = .current
    ) -> StandIn {
        let today = calendar.startOfDay(for: now)
        return StandIn(
            exerciseId: exerciseId,
            replacementId: replacementId,
            gymId: gymId,
            until: isTodayOnly ? calendar.date(byAdding: .day, value: 1, to: today) : nil,
            asksAt: isTodayOnly ? nil : calendar.date(byAdding: .day, value: StandIns.daysBeforeAsking, to: today),
            madeAt: now
        )
    }

    /// A machine that is out of order, rather than a choice made for the plan.
    var isRepair: Bool { planId == nil }

    /// How narrowly it was meant: the narrower of two wins.
    fileprivate var narrowness: Int {
        [slotId != nil, round != nil, gymId != nil].filter { $0 }.count
    }
}

/// Where and when a workout is trained, which decides the stand-ins it takes.
struct TrainingPlace {
    var planId: String?
    var round: Int?
    var gymId: String?
    var now = Date()
}

enum StandIns {

    /// Asked again after this long. Compound's own choice.
    static let daysBeforeAsking = 7

    static func matches(_ standIn: StandIn, slotId: String?, exerciseId: String, at place: TrainingPlace) -> Bool {
        standIn.exerciseId == exerciseId
            && (standIn.slotId == nil || standIn.slotId == slotId)
            && (standIn.planId == nil || standIn.planId == place.planId)
            && (standIn.round == nil || standIn.round == place.round)
            && (standIn.gymId == nil || standIn.gymId == place.gymId)
            && (standIn.until.map { place.now < $0 } ?? true)
    }

    /// The one that counts for an exercise there: the narrowest, then the newest. A machine out of order
    /// beats them all, whatever the plan had in mind.
    static func standIn(for exerciseId: String, slotId: String?, in all: [StandIn], at place: TrainingPlace) -> StandIn? {
        all.filter { matches($0, slotId: slotId, exerciseId: exerciseId, at: place) }
            .max { ($0.isRepair ? 1 : 0, $0.narrowness, $0.madeAt) < ($1.isRepair ? 1 : 0, $1.narrowness, $1.madeAt) }
    }

    /// `template` as it is trained at `place`. One whose exercise has left the library is skipped.
    static func applied(_ all: [StandIn], to template: WorkoutTemplateModel, at place: TrainingPlace, library: [ExerciseModel]) -> WorkoutTemplateModel {
        guard !all.isEmpty else { return template }
        var result = template
        result.exercises = template.exercises.map { slot in
            var slot = slot
            // Once more, for a plan's stand-in whose own machine is out of order.
            for _ in 0..<2 {
                guard let found = standIn(for: slot.exercise.id, slotId: slot.id, in: all, at: place),
                      let exercise = library.first(where: { $0.id == found.replacementId }) else { break }
                // Its sets, note and rest are the plan's for that place, whichever exercise fills it.
                slot.substituteExerciseIds = [slot.exercise.id] + slot.substituteExerciseIds.filter { $0 != exercise.id && $0 != slot.exercise.id }
                slot.exercise = exercise
            }
            return slot
        }
        return result
    }

    /// Without those that are over.
    static func current(_ all: [StandIn], now: Date = Date()) -> [StandIn] {
        all.filter { $0.until.map { now < $0 } ?? true }
    }

    /// `all` with `new`, in place of any made for the very same place.
    static func adding(_ new: StandIn, to all: [StandIn]) -> [StandIn] {
        all.filter { !isSamePlace($0, new) } + [new]
    }

    private static func isSamePlace(_ one: StandIn, _ other: StandIn) -> Bool {
        one.exerciseId == other.exerciseId && one.planId == other.planId && one.slotId == other.slotId
            && one.round == other.round && one.gymId == other.gymId
    }
}

extension GymProfileModel {

    /// Whether everything one way of doing `exercise` needs is here. An exercise that names no equipment
    /// can be done anywhere.
    func canDo(_ exercise: ExerciseModel) -> Bool {
        guard !exercise.equipmentVariations.isEmpty else { return true }
        let here = Set(allEquipment.filter(\.isActive).map(\.ref))
        return exercise.equipmentVariations.contains { Set($0.resistanceEquipment + $0.supportEquipment).isSubset(of: here) }
    }
}
