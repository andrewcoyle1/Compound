//
//  PlanTimeSaver.swift
//  Compound
//
//  Ways to make a workout of a plan shorter, each with the minutes it gets back. Pure.
//

import Foundation

struct PlanTimeSaver: Identifiable, Equatable {

    enum Way: Hashable {
        /// Two exercises as a superset.
        case pair(String, String)
        case takeOut(String)
        case shorterRests
        case move([String], toDay: String)
    }

    let way: Way
    /// Rounded, and at least one.
    let minutes: Int

    var id: Way { way }
}

@MainActor
enum PlanTime {

    /// The least a workout runs over by before anything is said. Compound's own choice.
    static let overBy = 10
    /// How many workouts say what is usual.
    static let usualFrom = 10
    static let fewestWorkouts = 3
    private static let restCut = 30
    private static let shortestRest = 60

    /// About how long the user's workouts take, to five minutes: the middle one of the last ten.
    static func usualMinutes(_ sessions: [WorkoutSessionModel]) -> Int? {
        let times = sessions
            .filter(\.isFinishedWorkout)
            .sorted { $0.dateCreated > $1.dateCreated }
            .prefix(usualFrom)
            .compactMap(\.activeDuration)
            .filter { $0 > 0 }
            .sorted()
        guard times.count >= fewestWorkouts else { return nil }
        return TodaysWorkoutCardPresenter.aboutMinutes(times[times.count / 2])
    }

    /// The ways that get anything back from `dayId`, one of each kind, in the order they cost least.
    /// `minutes` says how long a workout of the plan takes, in seconds.
    static func ways(for dayId: String, in plan: Mesocycle, seconds: (WorkoutTemplateModel) -> TimeInterval) -> [PlanTimeSaver] {
        guard let day = plan.workoutTemplates.first(where: { $0.id == dayId }) else { return [] }
        let before = seconds(day)
        return [pair(in: day), takeOut(of: day), .shorterRests, move(from: day, in: plan)].compactMap { way in
            guard let way,
                  let after = applying(way, to: plan, dayId: dayId).workoutTemplates.first(where: { $0.id == dayId }) else { return nil }
            let minutes = Int(((before - seconds(after)) / 60).rounded())
            return minutes > 0 ? PlanTimeSaver(way: way, minutes: minutes) : nil
        }
    }

    static func applying(_ way: PlanTimeSaver.Way, to plan: Mesocycle, dayId: String) -> Mesocycle {
        var plan = plan
        guard let index = plan.workoutTemplates.firstIndex(where: { $0.id == dayId }) else { return plan }
        let exercises = plan.workoutTemplates[index].exercises
        switch way {
        case .pair(let one, let other):
            plan.workoutTemplates[index].exercises = DefineWorkoutRules.grouping([one, other], in: exercises, groupId: "\(one)+\(other)")
        case .takeOut(let id):
            plan.workoutTemplates[index].exercises = DefineWorkoutRules.dissolvingLoneGroups(exercises.filter { $0.id != id })
        case .shorterRests:
            plan.workoutTemplates[index].exercises = exercises.map(shortened)
        case .move(let ids, let target):
            guard let place = plan.workoutTemplates.firstIndex(where: { $0.id == target }), place != index else { return plan }
            let moved = exercises.filter { ids.contains($0.id) }
            plan.workoutTemplates[index].exercises = DefineWorkoutRules.dissolvingLoneGroups(exercises.filter { !ids.contains($0.id) })
            plan.workoutTemplates[place].exercises += moved
            plan.workoutTemplates[place].exercises = DefineWorkoutRules.dissolvingLoneGroups(plan.workoutTemplates[place].exercises)
        }
        return plan
    }

    private static func shortened(_ slot: WorkoutTemplateExercise) -> WorkoutTemplateExercise {
        let rest = PlanMinutes.rest(slot)
        let less = max(rest - restCut, min(rest, shortestRest))
        guard less < rest else { return slot }
        var slot = slot
        slot.restSeconds = less
        return slot
    }

    // MARK: - Which exercises

    /// The last two on their own that share no main muscle, so neither tires the other. The first
    /// exercise is left alone: it is the one the workout is built on.
    private static func pair(in day: WorkoutTemplateModel) -> PlanTimeSaver.Way? {
        let free = Array(day.exercises.dropFirst().filter { $0.supersetGroupId == nil }.reversed())
        for (place, one) in free.enumerated() {
            if let other = free.dropFirst(place + 1).first(where: { mainMuscles($0).isDisjoint(with: mainMuscles(one)) }) {
                return .pair(other.id, one.id)
            }
        }
        return nil
    }

    /// The last exercise that isn't the only one for its muscle, else none.
    private static func takeOut(of day: WorkoutTemplateModel) -> PlanTimeSaver.Way? {
        day.exercises.dropFirst().last { slot in
            day.exercises.contains { $0.id != slot.id && !mainMuscles($0).isDisjoint(with: mainMuscles(slot)) }
        }.map { .takeOut($0.id) }
    }

    /// The last two to the workout with the fewest sets.
    private static func move(from day: WorkoutTemplateModel, in plan: Mesocycle) -> PlanTimeSaver.Way? {
        guard day.exercises.count > 3 else { return nil }
        let others = plan.workoutTemplates.filter { $0.id != day.id && !$0.exercises.isEmpty && $0.plannedSets < day.plannedSets }
        guard let target = others.min(by: { $0.plannedSets < $1.plannedSets }) else { return nil }
        return .move(day.exercises.suffix(2).map(\.id), toDay: target.id)
    }

    private static func mainMuscles(_ slot: WorkoutTemplateExercise) -> Set<Muscles> {
        Set(slot.exercise.muscleGroups.filter { $0.value == .primary }.keys)
    }
}
