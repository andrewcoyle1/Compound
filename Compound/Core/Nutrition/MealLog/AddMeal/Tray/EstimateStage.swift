//
//  EstimateStage.swift
//  Compound
//
//  What an AI made of a photo of the meal, or of the user's words for it. Nothing here is on the plate yet: each
//  food opens to be put right, and all of them are added or logged in one tap whether or not they were.
//

import SwiftUI

/// Foods that wait to be added, on the plate's own screen.
struct EstimateCard: View {
    let check: EstimateCheck
    let onOpen: () -> Void

    var body: some View {
        Button(action: onOpen) {
            HStack(spacing: Spacing.m) {
                picture
                    .frame(width: StripTile.height, height: StripTile.height)
                    .clipShape(.rect(cornerRadius: PlateMetrics.keyRadius, style: .continuous))
                    .accessibilityHidden(true)
                VStack(alignment: .leading, spacing: Spacing.xxs) {
                    Text(check.photo == nil ? "From Your Words" : "From Your Photo")
                        .plateFont(.plateTitle)
                        .foregroundStyle(.inkPrimary)
                    if check.isBeforeEstimate {
                        Text("Not estimated yet").plateFont(.note).foregroundStyle(.inkSecondary)
                    } else if !check.items.isEmpty {
                        Text("\(check.items.count) foods not added yet").plateFont(.note).foregroundStyle(.inkSecondary)
                    }
                }
                .multilineTextAlignment(.leading)
                Spacer(minLength: 0)
            }
            .padding(Spacing.s)
            .plateSurface()
        }
        .buttonStyle(.platePress)
        .accessibilityHint("Opens them to check and add")
    }

    @ViewBuilder
    private var picture: some View {
        if let photo = check.photo {
            Image(uiImage: photo).resizable().scaledToFill()
        } else {
            Image(systemName: Symbol.coach)
                .plateFont(.title)
                .foregroundStyle(.inkPrimary)
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                .background(.quietFill)
        }
    }
}

struct EstimateStage: View {
    let presenter: AddMealPresenter
    let check: EstimateCheck

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var isIn = false
    @FocusState private var isWriting: Bool

    private var state: MealEstimates.State { presenter.checkEstimate.state }
    private var isPhoto: Bool { check.photo != nil }

    var body: some View {
        VStack(alignment: .leading, spacing: Spacing.m) {
            if let photo = check.photo { picture(photo) }
            if presenter.isWaitingForSignal {
                kept
            } else if check.isBeforeEstimate {
                describing
            } else if check.items.isEmpty {
                outcome
            } else {
                foods
            }
        }
        .task(id: presenter.isWaitingForSignal) { await presenter.readOnceOnline() }
        .onAppear {
            withReducedMotionAnimation(.settle) { isIn = true }
        }
        .onChange(of: isWriting) { presenter.isWritingNote = isWriting }
        .onChange(of: presenter.isWritingNote) { _, isOn in isWriting = isOn }
    }

    /// Shrunk in from the camera's. Small while a food is open or a note is written, to leave them the room.
    private func picture(_ photo: UIImage) -> some View {
        Color.clear
            .frame(height: check.open == nil && !isWriting ? TrayMetrics.photo : StripTile.height)
            .overlay {
                Image(uiImage: photo).resizable().scaledToFill()
            }
            .clipShape(.rect(cornerRadius: Radius.xl, style: .continuous))
            .scaleEffect(isIn || reduceMotion ? 1 : 1.6, anchor: .top)
            .opacity(isIn ? 1 : 0.01)
            .accessibilityHidden(true)
    }

    // MARK: - Before it is sent

    @ViewBuilder
    private var describing: some View {
        words("Add what the photo can’t show, or just estimate it.")
        noteField
        retake
    }

    // MARK: - Its foods

    @ViewBuilder
    private var foods: some View {
        ScrollView(.horizontal) {
            HStack(spacing: Spacing.s) {
                ForEach(check.items, id: \.foodKey) { item in
                    let isOpen = item.foodKey == check.openKey
                    let isChecked = check.checked.contains(item.foodKey)
                    StripTile(
                        name: item.displayName,
                        calories: item.calories,
                        surface: isOpen ? .picked : isChecked ? .surface : .missing
                    ) { presenter.onGuessPressed(item) }
                        .accessibilityHint(isChecked ? Text(verbatim: "") : Text("A guess you haven’t checked"))
                        .accessibilityAddTraits(isOpen ? .isSelected : [])
                }
                StripAddButton(action: presenter.onGuessMissingPressed)
            }
            .foregroundStyle(.inkPrimary)
        }
        .scrollIndicators(.hidden)
        .scrollClipDisabled()
        .dynamicTypeSize(...DynamicTypeSize.xxLarge)
        if let item = check.open, let edit = check.edit {
            open(item, edit)
        } else {
            words("These are an AI’s guesses, and none is in your meal yet. Tap one to put it right.")
            asking
            noteField
            if isPhoto { retake }
        }
    }

    @ViewBuilder
    private func open(_ item: MealItemModel, _ edit: AmountEdit) -> some View {
        HStack(spacing: Spacing.s) {
            Text(verbatim: item.displayName)
                .plateFont(.title)
                .plateLines(2)
                .accessibilityAddTraits(.isHeader)
            Spacer(minLength: 0)
            Button("Swap Food", systemImage: Symbol.swap, action: presenter.onGuessSwapPressed)
            Button("Take Off", systemImage: Symbol.delete, action: presenter.onGuessRemoved)
        }
        .buttonStyle(.plateRoundOnCanvas)
        AmountStage(
            edit: edit,
            usual: nil,
            typing: check.typing,
            onChange: presenter.onGuessChanged,
            onFigure: presenter.onGuessFigurePressed
        )
        .id(check.openKey)
        if check.typing == nil {
            NutrientLine(nutrients: edit.item.nutrients)
            if presenter.isOpenGuessOwnFood {
                Text("The figures are your own food’s. The AI judged only how much.")
                    .plateFont(.note)
                    .foregroundStyle(.inkSecondary)
            }
        }
    }

    // MARK: - Saying more

    /// What a photo can't show, or the words themselves, to ask again with.
    private var noteField: some View {
        VStack(alignment: .leading, spacing: Spacing.s) {
            TextField(
                isPhoto ? "Add a note: cooked in butter, 200 g of rice" : "Describe the meal",
                text: Binding(get: { check.note }, set: { presenter.onNoteChanged($0) }),
                axis: .vertical
            )
            .plateFont(.body)
            .lineLimit(1...6)
            .focused($isWriting)
            .padding(PlateMetrics.padding)
            .plateSurface()
            // With the keyboard up it is the foot's.
            if check.isAsked, check.hasNewNote, !isWriting, state != .asking {
                Button("Estimate Again", systemImage: Symbol.coach) { Task { await presenter.onEstimatePressed() } }
                    .buttonStyle(PlateCanvasStyle())
            }
        }
    }

    /// How another estimate is going, over the foods there are already.
    @ViewBuilder
    private var asking: some View {
        if state == .asking {
            HStack(spacing: Spacing.s) {
                MarkLoader(style: .eaten)
                words("Analyzing meal…")
            }
        } else if let problem = state.problem(isPhoto: isPhoto) {
            words(problem)
        }
    }

    // MARK: - No signal

    @ViewBuilder
    private var kept: some View {
        VStack(alignment: .leading, spacing: Spacing.xs) {
            Text("Photo Kept").plateFont(.title).accessibilityAddTraits(.isHeader)
            Text("Reading it needs the internet. We’ll do it when you’re back. Until then it waits in Nutrition.")
                .plateFont(.body)
                .foregroundStyle(.inkSecondary)
        }
        PlateGrid(columns: 2) {
            ChoicePlate(
                title: String(localized: "Your Foods"), detail: String(localized: "always on this iPhone"),
                symbol: Symbol.food, isPicked: false, action: presenter.onCheckClosed
            )
            ChoicePlate(
                title: String(localized: "Just Calories"), detail: String(localized: "one number, done"),
                symbol: Symbol.calories, isPicked: false, action: presenter.onJustCaloriesPressed
            )
        }
    }

    // MARK: - Nothing to show yet

    /// Asked for the first time there is nothing but the wait. Afterwards, what went wrong and the ways on:
    /// after an answer whose foods were all taken off, only the ways on.
    @ViewBuilder
    private var outcome: some View {
        asking
        if state != .asking {
            noteField
            PlateGrid(columns: 2) {
                if isPhoto, !check.hasNewNote {
                    Button("Try the Photo Again") { Task { await presenter.onEstimatePressed() } }
                }
                Button("Look for a Food", action: presenter.onGuessMissingPressed)
            }
            .buttonStyle(PlateCanvasStyle())
            if isPhoto { retake }
        }
    }

    private func words(_ text: LocalizedStringKey) -> some View {
        Text(text).plateFont(.body).foregroundStyle(.inkSecondary)
    }

    private var retake: some View {
        PlateGrid(columns: 2) {
            Button("Retake", systemImage: Symbol.camera, action: presenter.onPhotographPressed)
            Button("Choose a Photo", systemImage: Symbol.photo, action: presenter.onChoosePhotoPressed)
        }
        .buttonStyle(PlateCanvasStyle())
    }
}

/// The foot while an estimate is checked: the keypad, or what the day would have left, and the two ways on.
struct EstimateFoot: View {
    @Bindable var presenter: AddMealPresenter

    var body: some View {
        let typing = Binding(get: { presenter.check?.typing }, set: { presenter.check?.typing = $0 })
        VStack(spacing: Spacing.m) {
            if let entry = Binding(whileTyping: typing), let edit = presenter.check?.edit {
                Keypad(entry: entry)
                Button(
                    "Set \(entry.wrappedValue.display()) \(edit.shownUnit)",
                    systemImage: Symbol.selected,
                    action: presenter.onGuessTyped
                )
                .buttonStyle(.platePrimaryWide)
            } else if presenter.check?.isBeforeEstimate == true {
                Button("Estimate", systemImage: Symbol.coach) { Task { await presenter.onEstimatePressed() } }
                    .buttonStyle(.platePrimaryWide)
            } else if presenter.isWritingNote {
                Button("Estimate Again", systemImage: Symbol.coach) { Task { await presenter.onEstimatePressed() } }
                    .buttonStyle(.platePrimaryWide)
                    .disabled(presenter.check?.hasNewNote != true)
            } else if presenter.isWaitingForSignal, presenter.mealLog.items.isEmpty {
                Button("Finish Later", action: presenter.onClosePressed).buttonStyle(.platePrimaryWide)
            } else {
                DayLeftCard(day: presenter.dayLeft, isInCard: true)
                let count = presenter.itemsWithGuesses.count
                Button(action: presenter.onLogPressed) {
                    Label(title(count), systemImage: Symbol.selected)
                }
                .buttonStyle(.platePrimaryWide)
                .disabled(count == 0 || presenter.isSaving)
                // Picking for a logged meal, adding them is what the main button does.
                if presenter.pendingCount != nil, !presenter.isPicking {
                    Button("Add to Meal", systemImage: Symbol.add, action: presenter.onAddGuessesPressed)
                        .buttonStyle(.plateQuietWide)
                        .disabled(presenter.isSaving)
                }
            }
        }
    }

    private func title(_ count: Int) -> LocalizedStringKey {
        presenter.isPicking ? "Add All \(count) Foods" : "Log All \(count) Foods"
    }
}
