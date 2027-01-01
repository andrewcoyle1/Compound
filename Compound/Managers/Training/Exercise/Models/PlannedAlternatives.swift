//
//  PlannedAlternatives.swift
//  Compound
//

/// The exercises a plan offers in another's place, as they are shown and counted.
enum PlannedAlternatives {

    /// `ids` in the plan's order, each once, and never the exercise itself. An imported plan can name a variant
    /// the library holds as the same exercise, and a swap can land on one of the alternatives, so a saved list
    /// may hold either.
    static func ids(_ ids: [String], for exerciseId: String) -> [String] {
        var seen: Set = [exerciseId]
        return ids.filter { seen.insert($0).inserted }
    }
}

extension WorkoutTemplateExercise {
    /// `substituteExerciseIds` to show: read this on a screen, and leave what is saved as it is.
    var alternativeIds: [String] { PlannedAlternatives.ids(substituteExerciseIds, for: exercise.id) }
}

extension WorkoutExerciseModel {
    /// `substituteExerciseIds` to show: read this on a screen, and leave what is saved as it is.
    var alternativeIds: [String] { PlannedAlternatives.ids(substituteExerciseIds, for: templateId) }
}
