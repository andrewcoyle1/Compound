//
//  FixSetSheets.swift
//  Compound
//
//  One set of a finished workout over its rulers, and one that was forgotten.
//

import SwiftUI

/// The figures of the set on its way in, with the keypad in place of the rulers while one is typed.
struct FixFigures: View {
    let presenter: WorkoutSessionDetailPresenter
    let session: WorkoutSessionModel

    var body: some View {
        if let exercise = presenter.draftExercise(in: session), let set = presenter.fixing.draft?.set {
            SetFigures(
                rulers: presenter.rulers(in: session),
                isAssisted: presenter.isAssisted(exercise),
                isPerHand: (set.loadCount ?? 1) > 1,
                loading: nil,
                note: nil,
                typing: presenter.fixing.typing?.metric,
                bands: presenter.bands(in: session),
                onChange: { presenter.setFigure($0, to: $1, in: session) },
                onStep: { presenter.onStepPressed($0, by: $1, in: session) },
                onFigure: { presenter.onFigurePressed($0) },
                onLastTime: { _ in },
                onBand: { presenter.onBandPressed($0) },
                onLoading: { }
            )
            if let typing = presenter.fixing.typing {
                Keypad(entry: Binding(
                    get: { presenter.fixing.typing?.entry ?? typing.entry },
                    set: { presenter.onKeypadChanged($0, in: session) }
                ))
            }
        }
    }
}

/// "Then this changes too": the total and the best, as they would be.
struct FixEffects: View {
    let total: String?
    let best: WorkoutBestChange?
    /// "Next time: 80 kg, was 82.5 kg"
    var next: String?
    var isOnStrava = false

    private var isFalling: Bool {
        if case .falls? = best { return true }
        return false
    }

    var body: some View {
        if total != nil || best != nil {
            VStack(alignment: .leading, spacing: Spacing.s) {
                if let total { line(total, symbol: Symbol.volume) }
                if let best { line(best.text, symbol: Symbol.personalRecord) }
                if let next { line(next, symbol: Symbol.goHigher) }
                if isOnStrava { line(String(localized: "Strava gets the change too"), symbol: Symbol.sendUp) }
            }
            .padding(Spacing.l)
            .frame(maxWidth: .infinity, alignment: .leading)
            .plateSurface()
            .reducedMotionAnimation(.plate, value: best)
            .reducedMotionAnimation(.plate, value: next)
        }
    }

    private func line(_ text: String, symbol: String) -> some View {
        HStack(alignment: .firstTextBaseline, spacing: Spacing.m) {
            Image(systemName: symbol).plateFont(.detail).frame(width: Spacing.xl).accessibilityHidden(true)
            Text(verbatim: text).plateFont(.detailStrong)
        }
    }
}

struct FixSetSheet: View {
    let presenter: WorkoutSessionDetailPresenter
    @Binding var session: WorkoutSessionModel

    var body: some View {
        SheetFrame(detents: [.large]) {
            if let exercise = presenter.draftExercise(in: session), let set = presenter.fixing.draft?.set {
                Text(verbatim: presenter.setTitle(set, of: exercise)).plateFont(.title).accessibilityAddTraits(.isHeader)
                FixFigures(presenter: presenter, session: session)
                if presenter.fixing.isAskingAboutSlip {
                    FixSlipNote(figures: presenter.spokenFigures(set, of: exercise))
                } else {
                    let after = presenter.preview(of: session)
                    FixEffects(
                        total: presenter.change(from: session, to: after).map {
                            String(localized: "\(presenter.volumeFigure(session: after)) \(presenter.volumeUnit) lifted, \($0)")
                        },
                        best: presenter.bestChange(in: session),
                        next: presenter.nextText(in: session),
                        isOnStrava: presenter.isOnStrava(session) && presenter.hasDraftChanges(in: session)
                    )
                }
            }
        }
        .task(id: presenter.fixing.draft) { await presenter.readNextWeight(in: session) }
        .footActions {
            FixSaveButtons(presenter: presenter, session: $session, title: String(localized: "Save the Change"), symbol: Symbol.selected) {
                Button("Delete Set", systemImage: Symbol.delete, role: .destructive) { presenter.onRemoveSetPressed(session: $session) }
                    .buttonStyle(PlateRoundStyle(size: PlateMetrics.actionWide, isOnCanvas: true))
            }
        }
    }
}

/// A weight far past anything lifted before.
private struct FixSlipNote: View {
    let figures: String

    var body: some View {
        ProgressNote(
            symbol: Symbol.warning,
            title: String(localized: "\(figures)?"),
            detail: String(localized: "That is at least twice your best. A point may be missing."),
            isWarning: true
        )
    }
}

/// Save, or the question about a slip: the weight that was probably meant, or the one that was typed.
private struct FixSaveButtons<Beside: View>: View {
    let presenter: WorkoutSessionDetailPresenter
    @Binding var session: WorkoutSessionModel
    let title: String
    let symbol: String
    @ViewBuilder var beside: Beside

    var body: some View {
        if presenter.fixing.isAskingAboutSlip, let meant = presenter.slipWeight(in: session) {
            let figure = meant.formatted(.number.precision(.fractionLength(0...2)))
            Button("Use \(figure)") { presenter.onUseSlipWeight(meant, in: session) }
                .buttonStyle(.platePrimaryWide)
            Button("It Was Right") { presenter.onSaveDraftPressed(session: $session) }
                .buttonStyle(PlateCanvasStyle())
        } else {
            HStack(spacing: Spacing.s) {
                Button(title, systemImage: symbol) { presenter.onSaveDraftPressed(session: $session) }
                    .buttonStyle(.platePrimaryWide)
                    .disabled(!presenter.hasDraftChanges(in: session))
                    .accessibilityIdentifier("SessionDetail.saveSet")
                beside
            }
        }
    }
}

/// "Which one?": the set goes in like the last one of that exercise, as done when the workout was.
struct FixForgottenSheet: View {
    let presenter: WorkoutSessionDetailPresenter
    @Binding var session: WorkoutSessionModel

    private var number: Int {
        guard let exercise = presenter.draftExercise(in: session), let set = presenter.fixing.draft?.set else { return 1 }
        var after = exercise
        after.sets.append(set)
        return after.workingSetNumber(for: set)
    }

    private var day: String { session.dateCreated.formatted(.dateTime.weekday(.wide)) }

    @Environment(\.ownExerciseMuscles) private var ownExerciseMuscles

    var body: some View {
        SheetFrame(detents: [.large]) {
            VStack(alignment: .leading, spacing: Spacing.xs) {
                Text("Which One?").plateFont(.title).accessibilityAddTraits(.isHeader)
                Text("It goes in as done on \(day), not today.").plateFont(.detail).foregroundStyle(.inkSecondary)
            }
            PlateGrid {
                ForEach(session.exercises) { exercise in card(exercise) }
                AddPlate(title: String(localized: "Another Exercise"), detail: String(localized: "it goes at the end")) {
                    presenter.onForgottenExercisePressed()
                }
            }
            if presenter.fixing.draft?.isNew == true {
                Text("Set \(number)").plateFont(.title).accessibilityAddTraits(.isHeader)
                FixFigures(presenter: presenter, session: session)
                if presenter.fixing.isAskingAboutSlip, let exercise = presenter.draftExercise(in: session), let set = presenter.fixing.draft?.set {
                    FixSlipNote(figures: presenter.spokenFigures(set, of: exercise))
                }
            }
        }
        .footActions {
            FixSaveButtons(presenter: presenter, session: $session, title: String(localized: "Add Set \(number)"), symbol: Symbol.add) { EmptyView() }
        }
    }

    private func card(_ exercise: WorkoutExerciseModel) -> some View {
        let isPicked = presenter.fixing.draft?.exerciseId == exercise.id
        return Button { presenter.onForgottenExercisePicked(exercise.id, in: session) } label: {
            ArtPlate(
                title: exercise.name,
                detail: String(localized: "after set \(exercise.loggedWorkingSets.pairedSetCount)"),
                imageName: presenter.imageName(for: exercise),
                focus: ownExerciseMuscles[exercise.templateId],
                surface: isPicked ? .picked : .surface
            )
        }
        .buttonStyle(.platePress)
        .accessibilityAddTraits(isPicked ? .isSelected : [])
    }
}
