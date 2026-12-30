//
//  FixWorkoutSheets.swift
//  Compound
//
//  What else can be wrong with a finished workout: the exercise, a clock left running, a note, and
//  whether it should be there at all.
//

import SwiftUI

/// "What was it really?" The sets move to another exercise, in this workout only.
struct FixExerciseSheet: View {
    let presenter: WorkoutSessionDetailPresenter
    @Binding var session: WorkoutSessionModel

    @State private var pickedId: String?

    var body: some View {
        if let logged = presenter.fixedExercise(in: session) {
            let choices = presenter.likelyExercises(for: logged)
            let picked = choices.first { $0.id == pickedId } ?? choices.first
            let sets = presenter.loggedSets(of: logged).count
            SheetFrame(detents: [.large]) {
                VStack(alignment: .leading, spacing: Spacing.xs) {
                    Text("What Was It Really?").plateFont(.title).accessibilityAddTraits(.isHeader)
                    Text("The \(sets) sets of \(logged.name) move with it.").plateFont(.detail).foregroundStyle(.inkSecondary)
                }
                PlateGrid {
                    ForEach(choices) { choice in
                        let isPicked = choice.id == picked?.id
                        Button { pickedId = choice.id } label: {
                            ArtPlate(
                                title: choice.name,
                                detail: presenter.moveDetail(from: logged, to: choice),
                                imageName: Constants.exerciseImageName(for: choice),
                                focus: MuscleFocus(choice),
                                surface: isPicked ? .picked : .surface
                            )
                        }
                        .buttonStyle(.platePress)
                        .accessibilityAddTraits(isPicked ? .isSelected : [])
                    }
                }
                Button("Another Exercise", systemImage: Symbol.search) { presenter.onSearchExercisesPressed() }
                    .buttonStyle(PlateCanvasStyle())
                ProgressNote(
                    symbol: Symbol.workout,
                    title: String(localized: "Only this workout"),
                    detail: String(localized: "Your plan still says \(logged.name).")
                )
            }
            .footAction(String(localized: "Move \(sets) Sets"), symbol: Symbol.moveLater, isEnabled: picked != nil) {
                if let picked { presenter.onMoveSetsPressed(to: picked, session: $session) }
            }
            .sensoryFeedback(.selection, trigger: pickedId)
        }
    }
}

/// "Six hours?" The clock ran on after the last set.
struct FixLeftRunningSheet: View {
    let presenter: WorkoutSessionDetailPresenter
    @Binding var session: WorkoutSessionModel

    var body: some View {
        if let took = WorkoutFix.durationToLastSet(session), let ran = session.activeDuration, let end = session.endedAt {
            let length = WorkoutSessionDetailPresenter.lengthText
            SheetFrame {
                VStack(alignment: .leading, spacing: Spacing.xs) {
                    Text("\(length(ran))?").plateFont(.title).accessibilityAddTraits(.isHeader)
                    Text("You logged your last set \(length(took)) in. After that it just ran.")
                        .plateFont(.body)
                        .foregroundStyle(.inkSecondary)
                }
                VStack(spacing: Spacing.s) {
                    GeometryReader { box in
                        HStack(spacing: Spacing.xs) {
                            RoundedRectangle(cornerRadius: Radius.m, style: .continuous)
                                .fill(.doneMark)
                                .frame(width: box.size.width * min(max(took / ran, 0.05), 0.95))
                            DashedOutline(radius: Radius.m)
                        }
                    }
                    .frame(height: PlateMetrics.actionWide)
                    HStack {
                        Text(session.dateCreated, format: .dateTime.hour().minute())
                        Spacer()
                        Text(end, format: .dateTime.hour().minute())
                    }
                    .plateFont(.note)
                    .foregroundStyle(.inkSecondary)
                }
                .padding(Spacing.l)
                .plateSurface()
                .accessibilityHidden(true)
                ProgressNote(
                    symbol: Symbol.selected,
                    title: String(localized: "Only the time changes"),
                    detail: String(localized: "Your sets and records stay as they are.")
                )
            }
            .footActions {
                Button("Cut It to \(length(took))") { presenter.onCutPressed(session: $session) }.buttonStyle(.platePrimaryWide)
                Button("It Really Took \(length(ran))") { presenter.onReallyTookPressed(session: session) }.buttonStyle(PlateCanvasStyle())
            }
        }
    }
}

struct FixNoteSheet: View {
    let presenter: WorkoutSessionDetailPresenter
    @Binding var session: WorkoutSessionModel

    @State private var text: String?
    @FocusState private var isFocused: Bool

    var body: some View {
        SheetFrame {
            Text(verbatim: presenter.fixedExercise(in: session)?.name ?? session.name).plateFont(.title).accessibilityAddTraits(.isHeader)
            TextField(
                "Note",
                text: Binding(get: { text ?? presenter.note(in: session) }, set: { text = $0 }),
                prompt: Text("Add notes here..."),
                axis: .vertical
            )
            .plateFont(.body)
            .lineLimit(4...)
            .textInputAutocapitalization(.sentences)
            .focused($isFocused)
            .padding(Spacing.l)
            .plateSurface()
        }
        .footAction(String(localized: "Save the Note"), symbol: Symbol.selected, isEnabled: text != nil && text != presenter.note(in: session)) {
            presenter.onSaveNotePressed(text ?? "", session: $session)
        }
        .onAppear { isFocused = true }
    }
}

/// What goes with the workout, before it goes. `isEmpty`: its last set is what was being deleted.
struct FixDeleteSheet: View {
    let presenter: WorkoutSessionDetailPresenter
    let session: WorkoutSessionModel
    let isEmpty: Bool

    var body: some View {
        SheetFrame {
            VStack(alignment: .leading, spacing: Spacing.xs) {
                Text(isEmpty ? "Nothing Would Be Left" : "Delete This Workout?").plateFont(.title).accessibilityAddTraits(.isHeader)
                Text(isEmpty ? "This is the only set in the workout." : "You can put it back for 30 days, from Past Workouts on this phone.")
                    .plateFont(.body)
                    .foregroundStyle(.inkSecondary)
            }
            VStack(alignment: .leading, spacing: Spacing.s) {
                Text("This goes with it").plateFont(.plateTitle)
                ForEach(presenter.deleteConsequences(session: session), id: \.self) { line in
                    Text(verbatim: line).plateFont(.detail).foregroundStyle(.inkSecondary)
                }
            }
            .padding(Spacing.l)
            .frame(maxWidth: .infinity, alignment: .leading)
            .plateSurface()
        }
        .footActions {
            Button(isEmpty ? "Keep the Set" : "Keep It") { presenter.fixing.sheet = nil }.buttonStyle(.platePrimaryWide)
            Button("Delete the Workout", systemImage: Symbol.delete, role: .destructive) { presenter.onDeleteConfirmed(session: session) }
                .buttonStyle(PlateCanvasStyle())
        }
    }
}
