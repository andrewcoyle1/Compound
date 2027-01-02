//
//  WorkoutTrackerView+Foot.swift
//  Compound
//
//  The foot of the workout: the one orange button, with what follows it or a quiet choice above.
//

import SwiftUI

extension WorkoutTrackerView {

    @ViewBuilder
    var foot: some View {
        if presenter.moment == .list {
            FootFigure(
                figure: "\(presenter.setsLeft)",
                unit: String(localized: "to go", comment: "After the number of sets left in a workout"),
                detail: presenter.setsLeft == 0 ? String(localized: "every set is done") : presenter.minutesLeftText
            ) {
                Button(presenter.setsLeft == 0 ? "Finish" : "Finish Early", systemImage: Symbol.finish, action: presenter.onFinishPressed)
                    .buttonStyle(.plateQuiet)
            }
            .padding(.horizontal, PlateMetrics.footPadding)
            .padding(.top, Spacing.l)
            .padding(.bottom, Spacing.m)
            .frame(maxWidth: ContentWidth.readable)
            .frame(maxWidth: .infinity)
            .background { FootSurface() }
            .transition(.move(edge: .bottom))
        } else {
            VStack(spacing: Spacing.m) {
                if presenter.stage.typing != nil { keypad } else { quietRow }
                primaryButton
            }
            .padding(.horizontal, Spacing.l)
            .padding(.vertical, Spacing.s)
            .frame(maxWidth: ContentWidth.readable)
            .frame(maxWidth: .infinity)
            .background { if presenter.moment != .holding { Color.canvas.ignoresSafeArea() } }
        }
    }

    // MARK: - The button

    private var primaryButton: some View {
        Button {
            presenter.onPrimarySlotPressed()
            returnFocusToPrimaryCTA()
        } label: {
            HStack(spacing: Spacing.s) {
                Image(systemName: presenter.primarySlotSymbol)
                Text(verbatim: presenter.primarySlotTitle)
                    .contentTransition(.opacity)
            }
        }
        .buttonStyle(.platePrimaryWide)
        .disabled(!presenter.isPrimarySlotEnabled)
        .accessibilityFocused($isPrimaryCTAFocused)
        .accessibilityLabel(Text(verbatim: presenter.primarySlotTitle))
        .accessibilityInputLabels(presenter.primarySlotInputLabels)
        .keyboardShortcut(.return, modifiers: .command)
        .accessibilityIdentifier("WorkoutTracker.logButton")
    }

    /// A log redraws the button and the screen above it, and VoiceOver's cursor used to land wherever
    /// the redraw left it. It goes back to the button once the new state is drawn, so the next double
    /// tap logs the next set (a11y.md C1). Without VoiceOver this does nothing.
    private func returnFocusToPrimaryCTA() {
        Task { @MainActor in
            // After the redraw: set during it, the focus goes to the element being replaced.
            try? await Task.sleep(for: .milliseconds(300))
            isPrimaryCTAFocused = true
        }
    }

    // MARK: - Above it

    @ViewBuilder
    private var quietRow: some View {
        switch presenter.moment {
        case .paused:
            PlateButtonPair {
                Button("Finish Early", systemImage: Symbol.finish, action: presenter.onFinishPressed)
                Button("Discard", systemImage: Symbol.delete, role: .destructive, action: presenter.onDiscardWorkoutPressed)
            }
            .buttonStyle(PlateCanvasStyle())
        case .allDone:
            // Stacked, they would take half the screen from what was done, so there they scroll after it.
            if !dynamicTypeSize.isAccessibilitySize, !presenter.isTenMinutesUp { allDoneButtons }
        case .holding:
            Button("Type It Instead", systemImage: Symbol.keypad, action: presenter.onTypeTimePressed)
                .buttonStyle(PlateCanvasStyle())
        case .fixing:
            fixRow
        case .set:
            setRow
        case .empty, .list, .between:
            EmptyView()
        }
    }

    var allDoneButtons: some View {
        VStack(spacing: Spacing.m) {
            if presenter.showsPrivateTip { TipPlate(tip: PrivateWorkoutTip(), pointsAt: .trailingHalf) }
            allDonePair
        }
        .task { await presenter.updatePrivateTip() }
    }

    private var allDonePair: some View {
        PlateButtonPair {
            Button("Add a Note", systemImage: Symbol.note, action: presenter.onWorkoutNotesPressed)
            if presenter.canKeepPrivate {
                // One more set is in the menu.
                Button(presenter.isKeptPrivate ? "Only Me" : "Friends See It", systemImage: presenter.isKeptPrivate ? Symbol.locked : Symbol.friends) {
                    presenter.onWhoSeesItPressed()
                }
                .accessibilityHint("Changes who sees this workout")
                .accessibilityIdentifier("WorkoutTracker.whoSees")
            } else {
                Button("One More Set", systemImage: Symbol.add, action: presenter.onAddSetPressed)
            }
        }
        .buttonStyle(PlateCanvasStyle())
    }

    @ViewBuilder
    private var fixRow: some View {
        if let fixing = presenter.stage.fixing {
            VStack(spacing: Spacing.s) {
                if fixing.isLogged, !moveTargets(for: fixing).isEmpty {
                    Button("It Was Another Exercise", systemImage: Symbol.swap) {
                        presenter.stage.sheet = .move(setId: fixing.draft.id)
                    }
                }
                PlateButtonPair {
                    Button("Cancel", action: presenter.onCancelFixPressed)
                    Button("Delete This Set", systemImage: Symbol.delete, role: .destructive) { deleteSet(fixing) }
                        .accessibilityIdentifier("WorkoutTracker.deleteSet")
                }
            }
            .buttonStyle(PlateCanvasStyle())
        }
    }

    @ViewBuilder
    private var setRow: some View {
        VStack(spacing: Spacing.s) {
            if let end = presenter.runningRestEnd {
                RestCard(
                    title: presenter.nextSet?.set.isSubSet == true ? String(localized: "Breathe") : String(localized: "Rest"),
                    startedAt: min(presenter.restStartedAt ?? .now, end),
                    endsAt: end,
                    isCompact: true
                )
            }
            if case .startHold? = presenter.primarySlot {
                Button("Type It Instead", systemImage: Symbol.keypad, action: presenter.onTypeTimePressed)
                    .buttonStyle(PlateCanvasStyle())
            } else if presenter.repsSoFar != nil {
                Button("That Was the Last One", systemImage: Symbol.finish, action: presenter.onLastMiniPressed)
                    .buttonStyle(PlateCanvasStyle())
            } else if presenter.runningRestEnd == nil, !dynamicTypeSize.isAccessibilitySize {
                followingCard
            }
        }
    }

    /// "Rest 2:00, then set 3". It opens all the exercises.
    @ViewBuilder
    private var followingCard: some View {
        if let following = presenter.following {
            let isPartner = following.item.exercise.id != presenter.nextSet?.exercise.id
            Button(action: presenter.onNamePressed) {
                HStack(spacing: Spacing.s) {
                    if isPartner {
                        LoggedExerciseArt(imageName: following.item.exercise.imageName, exerciseId: following.item.exercise.templateId)
                            .frame(width: PlateMetrics.target, height: PlateMetrics.target)
                    }
                    Text(verbatim: following.rest.map { String(localized: "Rest \(Format.duration(TimeInterval($0)))") } ?? String(localized: "No rest"))
                        .plateFont(.detail)
                        .monospacedDigit()
                        .foregroundStyle(.inkSecondary)
                    Spacer(minLength: Spacing.s)
                    Text("then \(presenter.followingText(following.item))")
                        .plateFont(.action)
                        .lineLimit(2)
                        .minimumScaleFactor(0.7)
                        .multilineTextAlignment(.trailing)
                    Image(systemName: Symbol.choose).plateFont(.note).foregroundStyle(.inkSecondary)
                }
                .padding(.horizontal, Spacing.l)
                .frame(maxWidth: .infinity, minHeight: PlateMetrics.actionWide)
                .plateSurface()
            }
            .buttonStyle(.platePress)
            .accessibilityElement(children: .combine)
            .accessibilityHint("Shows all exercises")
        }
    }

    // MARK: - The keypad

    private var keypad: some View {
        VStack(spacing: Spacing.s) {
            if let typing = presenter.stage.typing {
                Keypad(entry: Binding(
                    get: { presenter.stage.typing?.entry ?? typing.entry },
                    set: { presenter.onKeypadChanged($0) }
                ))
            }
            Button("Back to the Ruler", systemImage: Symbol.ruler, action: presenter.onKeypadDone)
                .buttonStyle(PlateCanvasStyle())
        }
    }
}
