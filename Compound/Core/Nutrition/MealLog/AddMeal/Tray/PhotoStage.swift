//
//  PhotoStage.swift
//  Compound
//
//  What was seen in a photo of the meal, under the photo: each food opens here to be put right, and all of
//  them are logged in one tap whether or not they were.
//

import SwiftUI

/// The photo on the plate's own screen, to go back to checking it.
struct TrayPhoto: View {
    let photo: UIImage
    let onOpen: () -> Void

    var body: some View {
        Button(action: onOpen) {
            HStack(spacing: Spacing.m) {
                Image(uiImage: photo)
                    .resizable()
                    .scaledToFill()
                    .frame(width: StripTile.height, height: StripTile.height)
                    .clipShape(.rect(cornerRadius: PlateMetrics.keyRadius, style: .continuous))
                    .accessibilityHidden(true)
                Text("From Your Photo").plateFont(.plateTitle).foregroundStyle(.inkPrimary)
                Spacer(minLength: 0)
            }
            .padding(Spacing.s)
            .plateSurface()
        }
        .buttonStyle(.platePress)
        .accessibilityHint("Opens the foods seen in it")
    }
}

struct PhotoStage: View {
    let presenter: AddMealPresenter
    let photo: PhotoCheck

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var isIn = false

    var body: some View {
        VStack(alignment: .leading, spacing: Spacing.m) {
            picture
            if presenter.isWaitingForSignal {
                kept
            } else if presenter.photoItems.isEmpty {
                outcome
            } else {
                foods
            }
        }
        .task(id: presenter.isWaitingForSignal) { await presenter.readOnceOnline() }
        .onAppear {
            withReducedMotionAnimation(.settle) { isIn = true }
        }
    }

    /// Shrunk in from the camera's.
    private var picture: some View {
        Color.clear
            .frame(height: photo.typing == nil ? TrayMetrics.photo : StripTile.height)
            .overlay {
                Image(uiImage: photo.image).resizable().scaledToFill()
            }
            .clipShape(.rect(cornerRadius: Radius.xl, style: .continuous))
            .scaleEffect(isIn || reduceMotion ? 1 : 1.6, anchor: .top)
            .opacity(isIn ? 1 : 0.01)
            .accessibilityHidden(true)
    }

    // MARK: - Its foods

    @ViewBuilder
    private var foods: some View {
        ScrollView(.horizontal) {
            HStack(spacing: Spacing.s) {
                ForEach(presenter.photoItems, id: \.foodKey) { item in
                    let isOpen = item.foodKey == photo.openKey
                    let isChecked = photo.checked.contains(item.foodKey)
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
        if let item = presenter.openGuess, let edit = photo.edit {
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
                typing: photo.typing,
                onChange: presenter.onGuessChanged,
                onFigure: presenter.onGuessFigurePressed
            )
            .id(photo.openKey)
            if photo.typing == nil { NutrientLine(nutrients: edit.item.nutrients) }
        } else {
            Text("These are an AI’s guesses. Tap one to put it right, or log them as they are.")
                .plateFont(.body)
                .foregroundStyle(.inkSecondary)
            retake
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
                symbol: Symbol.food, isPicked: false, action: presenter.onPhotoDone
            )
            ChoicePlate(
                title: String(localized: "Just Calories"), detail: String(localized: "one number, done"),
                symbol: Symbol.calories, isPicked: false, action: presenter.onJustCaloriesPressed
            )
        }
    }

    // MARK: - Nothing to show yet

    @ViewBuilder
    private var outcome: some View {
        switch presenter.photoEstimate.state {
        case .idle, .asking:
            HStack(spacing: Spacing.s) {
                MarkLoader(style: .eaten)
                Text("Analyzing meal…").plateFont(.body).foregroundStyle(.inkSecondary)
            }
        case .found(let count) where count > 0:
            again
        case .found:
            words("No foods recognized. Retake the photo in good light, or use Search or Describe.")
            retake
        case .offline:
            words("You're offline. Connect to the internet to analyze this photo.")
            again
        case .failed:
            words("Couldn't recognize the food in this photo. Retake it in good light, or use Search or Describe.")
            again
            retake
        }
    }

    private func words(_ text: LocalizedStringKey) -> some View {
        Text(text).plateFont(.body).foregroundStyle(.inkSecondary)
    }

    private var again: some View {
        PlateGrid(columns: 2) {
            Button("Try the Photo Again") { Task { await presenter.onTryPhotoAgainPressed() } }
            Button("Look for a Food", action: presenter.onGuessMissingPressed)
        }
        .buttonStyle(PlateCanvasStyle())
    }

    private var retake: some View {
        PlateGrid(columns: 2) {
            Button("Retake", systemImage: Symbol.camera, action: presenter.onPhotographPressed)
            Button("Choose from Library", systemImage: Symbol.photo, action: presenter.onChoosePhotoPressed)
        }
        .buttonStyle(PlateCanvasStyle())
    }
}

/// The foot while a photo's foods are checked: the keypad, or what the day has left and Log.
struct PhotoFoot: View {
    @Bindable var presenter: AddMealPresenter

    var body: some View {
        let typing = Binding(get: { presenter.photo?.typing }, set: { presenter.photo?.typing = $0 })
        VStack(spacing: Spacing.m) {
            if let entry = Binding(whileTyping: typing), let edit = presenter.photo?.edit {
                Keypad(entry: entry)
                Button(
                    "Set \(entry.wrappedValue.display()) \(edit.shownUnit)",
                    systemImage: Symbol.selected,
                    action: presenter.onGuessTyped
                )
                .buttonStyle(.platePrimaryWide)
            } else if presenter.isWaitingForSignal, presenter.mealLog.items.isEmpty {
                Button("Finish Later", action: presenter.onClosePressed).buttonStyle(.platePrimaryWide)
            } else {
                DayLeftCard(day: presenter.dayLeft, isInCard: true)
                let count = presenter.mealLog.items.count
                Button(action: presenter.onLogPressed) {
                    Label(title(count), systemImage: Symbol.selected)
                }
                .buttonStyle(.platePrimaryWide)
                .disabled(count == 0 || presenter.isSaving)
            }
        }
    }

    private func title(_ count: Int) -> LocalizedStringKey {
        presenter.isPicking ? "Add All \(count) Foods" : "Log All \(count) Foods"
    }
}
