//
//  PlanSwapChoices.swift
//  Compound
//

import Foundation

/// A muscle's sets a round, before and after a swap.
struct PlanSwapEffect: Equatable {
    let muscle: Muscles
    let before: Double
    let after: Double
}

/// What could take an exercise's place in a plan, and what each would mean. Pure.
struct PlanSwapChoice: Identifiable, Equatable {
    let exercise: ExerciseModel
    let isInWorkout: Bool
    /// How many of the last workouts had it.
    let timesDone: Int

    var id: String { exercise.id }

    var detail: String {
        if isInWorkout { return String(localized: "already in this workout") }
        return timesDone == 0 ? String(localized: "never done") : String(localized: "done \(timesDone) times")
    }
}

enum PlanSwap {

    static let choicesShown = 5

    /// The plan's own alternatives first, then those that train the same main muscles, the ones done most
    /// leading. One already in the workout goes last: it is a real choice, but rarely the one wanted.
    static func choices(
        for exercise: WorkoutTemplateExercise,
        in day: WorkoutTemplateModel,
        library: [ExerciseModel],
        sessions: [WorkoutSessionModel]
    ) -> [PlanSwapChoice] {
        choices(
            for: exercise.exercise, planned: exercise.substituteExerciseIds,
            inWorkout: Set(day.exercises.map(\.exercise.id)), library: library, sessions: sessions
        )
    }

    static func choices(
        for exercise: ExerciseModel,
        planned plannedIds: [String],
        inWorkout: Set<String>,
        library: [ExerciseModel],
        sessions: [WorkoutSessionModel]
    ) -> [PlanSwapChoice] {
        let times = timesDone(sessions)
        let muscles = mainMuscles(exercise)
        let planned = plannedIds.compactMap { id in library.first { $0.id == id } }
        let alike = library
            .filter { !muscles.isDisjoint(with: mainMuscles($0)) }
            .map { (model: $0, alike: mainMuscles($0).symmetricDifference(muscles).count) }
            .sorted { (-times[$0.model.id, default: 0], $0.alike, $0.model.name) < (-times[$1.model.id, default: 0], $1.alike, $1.model.name) }
            .map(\.model)
        var seen: Set = [exercise.id]
        let choices = (planned + alike)
            .filter { seen.insert($0.id).inserted }
            .map { PlanSwapChoice(exercise: $0, isInWorkout: inWorkout.contains($0.id), timesDone: times[$0.id, default: 0]) }
        return Array((choices.filter { !$0.isInWorkout } + choices.filter(\.isInWorkout)).prefix(choicesShown))
    }

    /// `slot` with another exercise: the sets, reps and rest stay, and what was written about the old one
    /// goes with it.
    static func swapping(_ slot: WorkoutTemplateExercise, to exercise: ExerciseModel) -> WorkoutTemplateExercise {
        var result = slot
        result.exercise = exercise
        result.notes = nil
        result.linkURL = nil
        // The old one stays a choice, to go back to.
        result.substituteExerciseIds = [slot.exercise.id] + slot.substituteExerciseIds.filter { $0 != exercise.id && $0 != slot.exercise.id }
        return result
    }

    /// The main muscle of either exercise whose sets a round change most, or the first when none do.
    static func muscleSets(in days: [WorkoutTemplateModel], slotId: String, to exercise: ExerciseModel) -> PlanSwapEffect? {
        let after = days.map { day in
            var result = day
            for index in result.exercises.indices where result.exercises[index].id == slotId {
                result.exercises[index].exercise = exercise
            }
            return result
        }
        guard let old = days.lazy.flatMap(\.exercises).first(where: { $0.id == slotId })?.exercise else { return nil }
        let setsBefore = sets(days), setsAfter = sets(after)
        let muscles = mainMuscles(old).union(mainMuscles(exercise)).sorted { $0.rawValue < $1.rawValue }
        let changes = muscles.map { PlanSwapEffect(muscle: $0, before: setsBefore[$0, default: 0], after: setsAfter[$0, default: 0]) }
        return changes.enumerated().max {
            (abs($0.element.before - $0.element.after), -$0.offset) < (abs($1.element.before - $1.element.after), -$1.offset)
        }?.element
    }

    private static func sets(_ days: [WorkoutTemplateModel]) -> [Muscles: Double] {
        let summaries = MuscleVolume.targetSummaries(exercises: days.flatMap(\.exercises))
        return Dictionary(summaries.map { ($0.muscle, $0.weightedTargetSets) }, uniquingKeysWith: +)
    }

    private static func mainMuscles(_ exercise: ExerciseModel) -> Set<Muscles> {
        Set(exercise.muscleGroups.filter { $0.value == .primary }.keys)
    }

    private static func timesDone(_ sessions: [WorkoutSessionModel]) -> [String: Int] {
        let ids = sessions.filter { $0.isFinishedWorkout }.flatMap { session in Set(session.exercises.map(\.templateId)) }
        return Dictionary(ids.map { ($0, 1) }, uniquingKeysWith: +)
    }
}
