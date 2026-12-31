//
//  ExercisePlanSection.swift
//  Compound
//
//  The set-target editor's plan for a template exercise: warm-ups, rest, notes, link, weekly
//  variation and substitutions. Rows only; the presenter holds every rule.
//

import SwiftUI

struct ExercisePlanSection: View {

    @Bindable var presenter: SetTargetPresenter

    @FocusState private var isLinkFocused: Bool

    var body: some View {
        PlateRows(title: String(localized: "Plan")) {
            MenuRow(
                name: String(localized: "Warm-up sets"),
                options: presenter.warmupSetChoices,
                selection: $presenter.warmupSetCount,
                title: { presenter.warmupSetTitle($0) }
            )
            .accessibilityIdentifier("SetTarget.warmupSets")
            MenuRow(
                name: String(localized: "Rest"),
                options: presenter.restSecondsChoices,
                selection: $presenter.restSeconds,
                title: { presenter.restTitle($0) }
            )
            TapRow(title: String(localized: "Targets by Round"), detail: presenter.variationSummary) { presenter.onVariesByWeekPressed() }
                .accessibilityIdentifier("SetTarget.variesByWeek")
        }
        TextPlate(title: "Notes", text: $presenter.notes, prompt: "Add notes here...", lines: 1...6)
        link

        Text("Substitutions").plateFont(.title).accessibilityAddTraits(.isHeader).padding(.top, Spacing.s)
        ForEach(presenter.substitutes) { exercise in
            HStack(spacing: Spacing.m) {
                ExerciseArtSpace(imageName: Constants.exerciseImageName(for: exercise), focus: MuscleFocus(exercise))
                    .frame(width: PlateMetrics.actionWide, height: PlateMetrics.actionWide)
                Text(verbatim: exercise.name).plateFont(.plateTitle).frame(maxWidth: .infinity, alignment: .leading)
                Button("Remove \(exercise.name)", systemImage: Symbol.delete) { presenter.onRemoveSubstitutionPressed(exercise) }
                    .labelStyle(.iconOnly)
                    .buttonStyle(PlateRoundStyle(size: PlateMetrics.target))
            }
            .padding(PlateMetrics.padding)
            .plateSurface()
        }
        AddPlate(title: String(localized: "Add substitution")) { presenter.onAddSubstitutionPressed() }
    }

    /// Checked when the field is left, as the HIG asks of an address, rather than at every keystroke.
    private var link: some View {
        VStack(alignment: .leading, spacing: Spacing.xs) {
            Text("Link").plateFont(.note).foregroundStyle(.inkSecondary).accessibilityHidden(true)
            TextField("Link", text: $presenter.linkText, prompt: Text(verbatim: "https://"))
                .plateFont(.plateTitle)
                .keyboardType(.URL)
                .textContentType(.URL)
                .textInputAutocapitalization(.never)
                .autocorrectionDisabled()
                .focused($isLinkFocused)
                .onSubmit { presenter.onLinkSubmitted() }
                .onChange(of: isLinkFocused) { _, isFocused in
                    if !isFocused { presenter.onLinkSubmitted() }
                }
            if presenter.showsLinkError {
                InlineMessage(.error, "Enter a web address starting with http:// or https://")
            }
        }
        .padding(PlateMetrics.padding)
        .frame(maxWidth: .infinity, minHeight: PlateMetrics.actionWide, alignment: .leading)
        .plateSurface(isRinged: isLinkFocused)
        .onTapGesture { isLinkFocused = true }
    }
}
