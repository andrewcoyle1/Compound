//
//  EditorExerciseHeader.swift
//  Compound
//
//  A finished workout's exercise, as the row that opens onto its sets.
//

import SwiftUI

/// The picture, name and progress, the exercise's own note and this session's, and a button for
/// the notes.
struct EditorExerciseHeader: View {

    let exercise: WorkoutExerciseModel
    let imageName: String?
    /// The note kept on the exercise itself (`ExerciseTrackerPresenter.note(for:)`).
    let exerciseNote: String?

    @ScaledMetric(relativeTo: .body) private var thumbnailSide = ControlSize.thumbnail

    @Environment(\.ownExerciseMuscles) private var ownExerciseMuscles

    var body: some View {
        HStack(alignment: .center) {
            ExerciseImageView(name: exercise.name, imageName: imageName, focus: ownExerciseMuscles[exercise.templateId])
                .frame(width: thumbnailSide, height: thumbnailSide)
                .clipShape(.rect(cornerRadius: Radius.s, style: .continuous))
                .accessibilityHidden(true)

            VStack(alignment: .leading, spacing: Spacing.xxs) {
                Text(exercise.name)
                    .plateFont(.plateTitle)
                    .foregroundStyle(.inkPrimary)
                    .multilineTextAlignment(.leading)
                setProgress
                if let exerciseNote {
                    Text(exerciseNote)
                        .plateFont(.note)
                        .foregroundStyle(.inkSecondary)
                        .multilineTextAlignment(.leading)
                        .lineLimit(2)
                }
                if let sessionNote = exercise.notes {
                    Label(sessionNote, systemImage: Symbol.note)
                        .plateFont(.note)
                        .foregroundStyle(.inkPrimary)
                        .lineLimit(2)
                }
            }

            Spacer(minLength: 0)
        }
        .tappableBackground()
    }

    /// Counted in sets, not rows: three sets a side reads "Set 2/3", not "Set 4/6". A finished
    /// exercise gets a check as well as the colour.
    private var setProgress: some View {
        let isDone = exercise.loggedSetCount == exercise.workingSetCount
        return HStack(spacing: Spacing.xs) {
            if isDone {
                DoneMark().accessibilityHidden(true)
            }
            Text("Set \(min(exercise.loggedSetCount + 1, exercise.workingSetCount))/\(exercise.workingSetCount)")
        }
        .plateFont(.note)
        .foregroundStyle(isDone ? Color.inkPrimary : .inkSecondary)
        .accessibilityElement(children: .combine)
        .accessibilityValue(isDone ? String(localized: "All sets done") : "")
    }
}
