//
//  FirstDay.swift
//  Compound
//

import Foundation

/// A first workout for someone who has never lifted: three machines that keep the path of the weight, so
/// there is little to learn. Which three, and how many sets, are Compound's own choices.
enum FirstDay {

    static let id = "system-first-day"
    private static let lifts: [(id: String, reps: Int)] = [
        ("system-seated-leg-extension", 10), ("system-wide-grip-cable-lat-pulldown", 10), ("system-smith-machine-back-squat", 8)
    ]
    /// Reps still possible at the end of a set.
    private static let repsLeft = 3

    /// Nil until the library is there. Never saved: the workout started from it is.
    static func workout(library: [ExerciseModel]) -> WorkoutTemplateModel? {
        let slots = lifts.compactMap { lift -> WorkoutTemplateExercise? in
            guard let exercise = library.first(where: { $0.id == lift.id }) else { return nil }
            let targets = (1...3).map { SetTarget(setNumber: $0, minReps: lift.reps, maxReps: lift.reps, rirTarget: repsLeft) }
            return WorkoutTemplateExercise(id: "first-\(lift.id)", exercise: exercise, setTargets: targets, setRestTimers: true)
        }
        guard slots.count == lifts.count else { return nil }
        return WorkoutTemplateModel(
            id: id, authorId: "official", name: String(localized: "First Day"),
            description: String(localized: "Start lighter than you think. Stop while you could still do two or three more."),
            exercises: slots
        )
    }
}
