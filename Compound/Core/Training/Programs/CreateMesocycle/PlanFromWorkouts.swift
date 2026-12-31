//
//  PlanFromWorkouts.swift
//  Compound
//
//  A round made of the workouts someone has been doing. Pure but for the new ids.
//

import Foundation

enum PlanFromWorkouts {

    /// How far back counts as lately, and the most workouts a round takes from it. Compound's own choices.
    static let days = 28
    static let most = 6

    /// The different workouts finished lately, in the order they were last done. One from a plan or the
    /// library comes with its targets; one made up on the day, with the sets that were done.
    static func workouts(
        sessions: [WorkoutSessionModel],
        templates: [WorkoutTemplateModel],
        library: [ExerciseModel],
        authorId: String,
        now: Date
    ) -> [WorkoutTemplateModel] {
        let start = now.addingTimeInterval(-Double(days) * 86_400)
        let recent = sessions
            .filter { $0.isFinishedWorkout && $0.dateCreated >= start && $0.dateCreated <= now }
            .sorted { $0.dateCreated > $1.dateCreated }
        var seen: Set<String> = [], names: [String] = []
        var result: [WorkoutTemplateModel] = []
        for session in recent where result.count < most {
            // The same workout in two plans has two ids and one name.
            guard seen.insert(session.name.lowercased()).inserted else { continue }
            let known = templates.first { $0.id == session.workoutTemplateId && !$0.exercises.isEmpty }
            let made = known ?? WorkoutSessionTemplateBuilder.template(
                from: session, availableExercises: library, existingNames: [], authorId: authorId
            )
            guard let made else { continue }
            let day = PlanNewDay.copying(made, authorId: authorId, names: names)
            names.append(day.name)
            result.append(day)
        }
        return result.reversed()
    }
}
