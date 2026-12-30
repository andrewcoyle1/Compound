//
//  PoundsSlip.swift
//  Compound
//
//  Pounds typed where kilograms are logged: weights far past the usual that are ordinary once read as
//  pounds. How far and how near are Compound's own choices, and the app only asks.
//

import Foundation

struct PoundsSlip: Identifiable, Equatable {
    let exerciseId: String
    let exerciseName: String
    /// The heaviest of them, as it was typed.
    let typed: Double
    /// The heaviest weight ever lifted before.
    let bestKg: Double
    let setIds: Set<String>
    /// "175, 175, 170"
    let weights: [Double]

    var id: String { exerciseId }
    var meantKg: Double { Self.kilograms(typed) }

    /// This many times the best, or more, is asked about.
    static let farPast = 1.6
    /// And only when it is no more than this many times the best once read as pounds.
    static let ordinary = 1.15

    static func kilograms(_ pounds: Double) -> Double { UnitConversion.convertWeightToKg(pounds, from: ExerciseWeightUnit.pounds) }

    /// The first exercise that looks like it. `isKilograms` says how an exercise's weights are shown.
    static func find(
        in session: WorkoutSessionModel,
        history: [WorkoutSessionModel],
        isKilograms: (WorkoutExerciseModel) -> Bool
    ) -> PoundsSlip? {
        let others = history.filter { $0.id != session.id && $0.authorId == session.authorId && $0.isFinishedWorkout }
        return session.exercises.compactMap { exercise -> PoundsSlip? in
            guard exercise.trackingMode == .weightReps, isKilograms(exercise),
                  let best = WorkoutSessionHighlights.best(exercise.templateId, mode: .weightReps, in: others)?.value, best > 0 else { return nil }
            let sets = exercise.sets.filter { ($0.weightKg ?? 0) >= best * farPast && $0.completedAt != nil }
            let weights = sets.compactMap(\.weightKg)
            guard let top = weights.max(), kilograms(top) <= best * ordinary else { return nil }
            return PoundsSlip(
                exerciseId: exercise.id, exerciseName: exercise.name, typed: top, bestKg: best,
                setIds: Set(sets.map(\.id)), weights: weights
            )
        }.first
    }

    /// Every one of them read as pounds. The rest of the exercise stays.
    func fix(_ session: inout WorkoutSessionModel) {
        guard let place = session.exercises.firstIndex(where: { $0.id == exerciseId }) else { return }
        var exercises = session.exercises
        for index in exercises[place].sets.indices where setIds.contains(exercises[place].sets[index].id) {
            exercises[place].sets[index].weightKg = exercises[place].sets[index].weightKg.map(Self.kilograms)
        }
        session.updateExercises(exercises)
    }
}
