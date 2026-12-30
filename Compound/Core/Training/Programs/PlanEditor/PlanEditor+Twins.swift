//
//  PlanEditor+Twins.swift
//  Compound
//
//  The same exercise in another of the user's plans, when its sets change here. Every plan keeps its own
//  workouts, so the other one stays as it is unless it is picked.
//

import SwiftUI

struct PlanTwin: Identifiable, Equatable {
    let planId: String
    let planName: String
    let dayId: String
    let dayName: String
    let slotId: String
    let exerciseName: String
    let targets: [SetTarget]
    /// "3 × 6–8", which is what it has there.
    let was: String

    var id: String { "\(planId)/\(dayId)/\(slotId)" }
    var now: String { PlanTargets.text(targets) }
}

extension PlanEditor {

    /// One whose sets already say the same, or go by the round, is left out.
    static func twins(of changes: [PlanChange], in plan: Mesocycle, saved: Mesocycle, others: [Mesocycle], round: (String) -> Int) -> [PlanTwin] {
        changes.flatMap { change -> [PlanTwin] in
            guard case .exercise(let dayId, let slotId) = change.subject,
                  let now = plan.slot(slotId, in: dayId), let before = saved.slot(slotId, in: dayId),
                  now.exercise.id == before.exercise.id else { return [] }
            let targets = now.setTargets(forMicrocycle: round(dayId))
            guard PlanTargets.text(targets) != PlanTargets.text(before.setTargets(forMicrocycle: round(dayId))) else { return [] }
            return others.flatMap { other in
                other.workoutTemplates.flatMap { day in
                    day.exercises
                        .filter { $0.exercise.id == now.exercise.id && $0.setTargetsByMicrocycle.isEmpty && PlanTargets.text($0.setTargets) != PlanTargets.text(targets) }
                        .map {
                            PlanTwin(
                                planId: other.id, planName: other.name, dayId: day.id, dayName: day.name, slotId: $0.id,
                                exerciseName: now.exercise.name, targets: targets, was: PlanTargets.text($0.setTargets)
                            )
                        }
                }
            }
        }
    }
}

extension Mesocycle {

    func slot(_ slotId: String, in dayId: String) -> WorkoutTemplateExercise? {
        workoutTemplates.first { $0.id == dayId }?.exercises.first { $0.id == slotId }
    }

    func taking(_ twin: PlanTwin) -> Mesocycle {
        var plan = self
        guard let day = plan.workoutTemplates.firstIndex(where: { $0.id == twin.dayId }),
              let slot = plan.workoutTemplates[day].exercises.firstIndex(where: { $0.id == twin.slotId }) else { return self }
        plan.workoutTemplates[day].exercises[slot].setTargets = PlanTargets.withNewIds(twin.targets)
        return plan
    }
}

/// "Change it there too?", a row for each place the exercise is also in.
struct PlanTwinRows: View {
    let editor: PlanEditor

    var body: some View {
        let twins = editor.twins
        if !twins.isEmpty {
            Text("Change It There Too?").plateFont(.plateTitle).accessibilityAddTraits(.isHeader)
            ForEach(twins) { twin in
                let isPicked = editor.pickedTwins.contains(twin.id)
                ChoiceRow(
                    title: String(localized: "\(twin.exerciseName) in \(twin.planName)"),
                    detail: isPicked
                        ? String(localized: "\(twin.dayName): \(twin.now), was \(twin.was)")
                        : String(localized: "\(twin.dayName): stays at \(twin.was)"),
                    symbol: isPicked ? Symbol.selected : Symbol.notDone,
                    isPicked: isPicked
                ) { editor.onTwinPressed(twin) }
            }
        }
    }
}
