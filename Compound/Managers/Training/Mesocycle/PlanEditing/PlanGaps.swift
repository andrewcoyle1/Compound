//
//  PlanGaps.swift
//  Compound
//
//  The muscles a plan trains with no exercise of their own, and what would fill each gap. Pure.
//

import Foundation

struct PlanGap: Identifiable, Equatable {

    /// Muscles read together, as people talk about them.
    enum Area: String, CaseIterable, Identifiable {
        case back, chest, shoulders, biceps, triceps, quads, hamstrings, glutes, calves, abs

        var id: String { rawValue }

        var muscles: [Muscles] {
            switch self {
            case .back: return [.lats, .upperBack]
            case .chest: return [.chest]
            case .shoulders: return [.frontDelts, .sideDelts, .rearDelts]
            case .biceps: return [.biceps]
            case .triceps: return [.triceps]
            case .quads: return [.quads]
            case .hamstrings: return [.hamstrings]
            case .glutes: return [.glutes]
            case .calves: return [.calves]
            case .abs: return [.abs, .obliques]
            }
        }

        var name: String {
            switch self {
            case .back: return String(localized: "Back")
            case .shoulders: return String(localized: "Shoulders")
            default: return muscles[0].name
            }
        }
    }

    let area: Area
    /// Sets a round of exercises that are mainly for it.
    let sets: Int
    /// The workout with the most of them.
    let dayName: String?

    var id: Area { area }
}

/// An exercise to add, and the workout it goes in.
struct PlanGapFill: Equatable {
    let exercise: ExerciseModel
    let dayId: String
    let dayName: String
}

enum PlanGaps {

    /// Every area, the most trained first.
    static func areas(_ days: [WorkoutTemplateModel]) -> [PlanGap] {
        PlanGap.Area.allCases.enumerated().map { place, area in
            let byDay = days.map { (name: $0.name, sets: sets(for: area, in: $0)) }
            let most = byDay.max { $0.sets < $1.sets }
            let gap = PlanGap(area: area, sets: byDay.reduce(0) { $0 + $1.sets }, dayName: most.flatMap { $0.sets > 0 ? $0.name : nil })
            return (place: place, gap: gap)
        }
        .sorted { ($1.gap.sets, $0.place) < ($0.gap.sets, $1.place) }
        .map(\.gap)
    }

    /// What to add for `area`: the exercise done most among those mainly for it, in the workout that
    /// already trains the same half of the body and has the fewest sets.
    static func fill(_ area: PlanGap.Area, days: [WorkoutTemplateModel], library: [ExerciseModel], sessions: [WorkoutSessionModel], gym: GymProfileModel?) -> PlanGapFill? {
        fill(muscle: area.muscles[0], days: days, library: library, sessions: sessions, gym: gym)
    }

    static func fill(muscle: Muscles, days: [WorkoutTemplateModel], library: [ExerciseModel], sessions: [WorkoutSessionModel], gym: GymProfileModel?) -> PlanGapFill? {
        let used = Set(days.flatMap { $0.exercises.map(\.exercise.id) })
        let times = Dictionary(
            sessions.filter(\.isFinishedWorkout).flatMap { Set($0.exercises.map(\.templateId)) }.map { ($0, 1) }, uniquingKeysWith: +
        )
        let fitting = library.filter { exercise in
            !used.contains(exercise.id) && mainMuscles(exercise).contains(muscle) && (gym?.canDo(exercise) ?? true)
        }
        let best = fitting.min {
            (-times[$0.id, default: 0], mainMuscles($0).count, $0.name) < (-times[$1.id, default: 0], mainMuscles($1).count, $1.name)
        }
        let training = days.filter { !$0.exercises.isEmpty }
        let alike = training.filter { day in
            day.exercises.contains { mainMuscles($0.exercise).contains { $0.bodyRegion == muscle.bodyRegion } }
        }
        guard let best, let day = (alike.isEmpty ? training : alike).min(by: { $0.plannedSets < $1.plannedSets }) else { return nil }
        return PlanGapFill(exercise: best, dayId: day.id, dayName: day.name)
    }

    private static func sets(for area: PlanGap.Area, in day: WorkoutTemplateModel) -> Int {
        day.exercises.filter { !mainMuscles($0.exercise).isDisjoint(with: area.muscles) }.reduce(0) { $0 + $1.setTargets.count }
    }

    private static func mainMuscles(_ exercise: ExerciseModel) -> Set<Muscles> {
        Set(exercise.muscleGroups.filter { $0.value == .primary }.keys)
    }
}
