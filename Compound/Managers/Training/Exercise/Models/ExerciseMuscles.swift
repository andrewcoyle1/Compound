//
//  ExerciseMuscles.swift
//  Compound
//
//  Picking what an exercise trains, and changing an exercise that is already in plans.
//

import Foundation

extension Dictionary where Key == Muscles, Value == MuscleTargetType {
    /// One tap: it trains it. Two: it only helps. Three: neither.
    mutating func tap(_ muscle: Muscles) {
        switch self[muscle] {
        case nil: self[muscle] = .primary
        case .primary: self[muscle] = .secondary
        case .secondary: self[muscle] = nil
        }
    }
}

extension ExerciseModel {
    /// "Upper back, lats and biceps", the ones it is for first.
    var muscleNames: String {
        muscleGroups
            .sorted { ($0.value == .primary ? 0 : 1, $0.key.name) < ($1.value == .primary ? 0 : 1, $1.key.name) }
            .map(\.key.name)
            .formatted(.list(type: .and))
    }
}

extension WorkoutTemplateModel {
    /// A workout holds whole copies of its exercises. This is it with its copies of these brought up to date,
    /// or nil when it has none to change.
    func updating(_ exercises: [ExerciseModel]) -> WorkoutTemplateModel? {
        var template = self
        for index in template.exercises.indices {
            guard let new = exercises.first(where: { $0.id == template.exercises[index].exercise.id }) else { continue }
            template.exercises[index].exercise = new
        }
        return template == self ? nil : template
    }
}

extension Mesocycle {
    /// The same for every workout of a plan.
    func updating(_ exercises: [ExerciseModel]) -> Mesocycle? {
        var changed = false
        var plan = self
        plan.workoutTemplates = workoutTemplates.map { template in
            guard let new = template.updating(exercises) else { return template }
            changed = true
            return new
        }
        return changed ? plan : nil
    }
}

extension CoreInteractor {
    /// Changes some of the person's own exercises, there and in their workouts and plans. One that isn't in
    /// their library is left alone: saving it would bring a deleted one back.
    func updateOwnExercises(_ exercises: [ExerciseModel]) async throws {
        let ids = Set(userExercises.map(\.id))
        let changed = exercises.filter { ids.contains($0.id) }.map { exercise in
            var exercise = exercise
            exercise.dateModified = .now
            return exercise
        }
        for exercise in changed {
            try await saveExerciseModel(exercise: exercise, image: nil)
        }
        for template in userWorkoutTemplates.compactMap({ $0.updating(changed) }) {
            try await saveWorkoutTemplate(workoutTemplate: template, image: nil)
        }
        for plan in mesocycles.compactMap({ $0.updating(changed) }) {
            try await saveMesocycle(mesocycle: plan)
        }
    }
}
