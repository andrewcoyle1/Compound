//
//  WorkoutSessionDetailPresenter+Muscles.swift
//  Compound
//

import SwiftUI

extension WorkoutSessionDetailPresenter {
    /// What the workout trained: a muscle that was the main one of a hard set in full, one that only helped soft.
    func shades(of session: WorkoutSessionModel) -> [Muscles: MuscleShade] {
        let library = Dictionary(interactor.allExercises.map { ($0.id, $0) }) { _, last in last }
        var shades: [Muscles: MuscleShade] = [:]
        for exercise in session.exercises where MuscleVolume.hardSets(exercise) > 0 {
            for (muscle, role) in library[exercise.templateId]?.muscleGroups ?? [:] {
                if role == .primary { shades[muscle] = .full } else if shades[muscle] == nil { shades[muscle] = .soft }
            }
        }
        return shades
    }

    /// The weight plate this workout earned, on the reader's own.
    func milestone(of session: WorkoutSessionModel) -> Milestone? {
        guard isAuthor(sessionAuthorId: session.authorId) else { return nil }
        return Milestone.earned(by: session, in: interactor.workoutSessions)
    }
}

/// The body with a workout's muscles lit, and their names. Nothing when none is known.
struct WorkedMuscles: View {
    let shades: [Muscles: MuscleShade]

    private static let width: CGFloat = 150

    var body: some View {
        let main = names(.full)
        let helped = names(.soft)
        if !shades.isEmpty {
            AdaptiveStack(spacing: Spacing.l) {
                MuscleMap(shades: shades).frame(width: Self.width)
                VStack(alignment: .leading, spacing: Spacing.m) {
                    if let main { line("Trained", names: main) }
                    if let helped { line("Helped", names: helped) }
                }
                .frame(maxWidth: .infinity, alignment: .leading)
            }
            .padding(Spacing.l)
            .plateSurface()
            .accessibilityElement(children: .combine)
        }
    }

    private func line(_ title: LocalizedStringKey, names: String) -> some View {
        VStack(alignment: .leading, spacing: Spacing.xxs) {
            Text(title).plateFont(.plateTitle)
            Text(verbatim: names).plateFont(.detail).foregroundStyle(.inkSecondary)
        }
    }

    private func names(_ shade: MuscleShade) -> String? {
        let names = shades.filter { $0.value == shade }.map(\.key.name).sorted()
        return names.isEmpty ? nil : names.formatted(.list(type: .and, width: .narrow))
    }
}

#Preview {
    WorkedMuscles(shades: [.chest: .full, .triceps: .soft, .frontDelts: .soft, .quads: .full])
        .padding()
        .background(Color.canvas)
}
