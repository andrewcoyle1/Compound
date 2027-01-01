//
//  ExerciseMuscles.swift
//  Compound
//
//  Picking what an exercise trains, and changing it on one that is already in plans.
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
    /// A workout holds whole copies of its exercises. This is it with new muscles on its copies of one, or
    /// nil when it has none to change.
    func settingMuscles(_ muscles: [Muscles: MuscleTargetType], ofExercise id: String) -> WorkoutTemplateModel? {
        var template = self
        for index in template.exercises.indices where template.exercises[index].exercise.id == id {
            template.exercises[index].exercise.muscleGroups = muscles
        }
        return template == self ? nil : template
    }
}

extension Mesocycle {
    /// The same for every workout of a plan.
    func settingMuscles(_ muscles: [Muscles: MuscleTargetType], ofExercise id: String) -> Mesocycle? {
        var changed = false
        var plan = self
        plan.workoutTemplates = workoutTemplates.map { template in
            guard let new = template.settingMuscles(muscles, ofExercise: id) else { return template }
            changed = true
            return new
        }
        return changed ? plan : nil
    }
}

extension CoreInteractor {
    /// Changes what one of the person's own exercises trains, there and in their workouts and plans. One
    /// that isn't in their library is left alone: saving it would bring a deleted one back.
    func setMuscles(_ muscles: [Muscles: MuscleTargetType], ofOwnExercise id: String) async throws {
        guard var exercise = userExercises.first(where: { $0.id == id }) else { return }
        exercise.muscleGroups = muscles
        exercise.dateModified = .now
        try await saveExerciseModel(exercise: exercise, image: nil)
        for template in userWorkoutTemplates.compactMap({ $0.settingMuscles(muscles, ofExercise: id) }) {
            try await saveWorkoutTemplate(workoutTemplate: template, image: nil)
        }
        for plan in mesocycles.compactMap({ $0.settingMuscles(muscles, ofExercise: id) }) {
            try await saveMesocycle(mesocycle: plan)
        }
    }
}
