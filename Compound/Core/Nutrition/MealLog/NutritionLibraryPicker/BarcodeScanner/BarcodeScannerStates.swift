//
//  BarcodeScannerStates.swift
//  Compound
//
//  What the scanner shows in place of the camera, and typing in what it can't read.
//

#if !targetEnvironment(macCatalyst)
import PhotosUI
import SwiftUI

/// A barcode nobody has added a product for, or not its figures. Made once, it is found from then on.
struct UnknownBarcodeView: View {
    let presenter: BarcodeScannerPresenter

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: Spacing.l) {
                VStack(alignment: .leading, spacing: Spacing.xs) {
                    title.plateFont(.figureLarge).accessibilityAddTraits(.isHeader)
                    if let barcode = presenter.unknownBarcode {
                        Text(verbatim: barcode).plateFont(.detail).monospacedDigit().foregroundStyle(.inkSecondary)
                    }
                    explanation
                        .plateFont(.body)
                        .foregroundStyle(.inkSecondary)
                }
                Button("Scan the Label", systemImage: Symbol.camera, action: presenter.onScanLabelPressed)
                    .buttonStyle(.platePrimaryWide)
                    .settles(0)
                PlateGrid {
                    SheetTile(title: "Type It In", symbol: Symbol.keypad, action: presenter.onTypeItInPressed)
                        .settles(1)
                    if presenter.offersJustCalories {
                        SheetTile(title: "Just Calories", symbol: Symbol.calories, action: presenter.onJustCaloriesPressed)
                            .settles(2)
                    }
                    SheetTile(title: "Scan Again", symbol: Symbol.barcode, action: presenter.onRescanPressed)
                        .settles(3)
                    if presenter.productWithoutFigures != nil {
                        SheetTile(title: "Use Without Calories", symbol: Symbol.add, action: presenter.onUseWithoutFiguresPressed)
                            .settles(4)
                    }
                }
            }
            .padding(Spacing.l)
            .frame(maxWidth: ContentWidth.readable, alignment: .leading)
            .frame(maxWidth: .infinity)
        }
        .scrollBounceBehavior(.basedOnSize)
        .foregroundStyle(.inkPrimary)
    }

    private var title: Text {
        presenter.productWithoutFigures.map { Text(verbatim: $0.name) } ?? Text("New to Us")
    }

    private var explanation: Text {
        presenter.productWithoutFigures == nil
            ? Text("Nobody has added this product yet. You’ll only do this once: next time, just scan it.")
            : Text("Nobody has added this product’s calories yet. You’ll only do this once: next time, just scan it.")
    }
}

/// The camera is off, or there is none. A barcode can still be typed, or read from a photo.
struct NoCameraView: View {
    let presenter: BarcodeScannerPresenter
    @Binding var pickedPhoto: PhotosPickerItem?

    private var isOff: Bool { presenter.cameraAccess == .denied }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: Spacing.l) {
                VStack(alignment: .leading, spacing: Spacing.xs) {
                    Text(isOff ? "Camera Is Off" : "No Scanner Here").plateFont(.figureLarge).accessibilityAddTraits(.isHeader)
                    Text(isOff
                        ? "Turn it on in Settings to scan. Until then, there are other ways."
                        : "This device can’t scan with its camera, but there are other ways.")
                        .plateFont(.body)
                        .foregroundStyle(.inkSecondary)
                }
                if isOff {
                    Button("Open Settings", systemImage: Symbol.settings, action: presenter.onOpenSettingsPressed)
                        .buttonStyle(.platePrimaryWide)
                }
                PlateGrid {
                    SheetTile(
                        title: presenter.scanningMode == .barcode ? "Type the Barcode" : "Type the Label",
                        symbol: Symbol.keypad,
                        action: presenter.onManualEntryPressed
                    )
                    PhotosPicker(selection: $pickedPhoto, matching: .images) { ChoosePhotoTile() }
                        .buttonStyle(.platePress)
                }
                if presenter.isLookingUpBarcode || presenter.isParsingLabel {
                    HStack(spacing: Spacing.s) {
                        MarkLoader(style: .eaten)
                        Text(presenter.isParsingLabel ? "Reading the label…" : "Looking up product…").plateFont(.action)
                    }
                } else if let error = presenter.barcodeError ?? presenter.labelError {
                    Text(verbatim: error).plateFont(.body)
                    Button("Type It In", action: presenter.onTypeItInPressed).buttonStyle(.plateQuiet)
                }
            }
            .padding(Spacing.l)
            .frame(maxWidth: ContentWidth.readable, alignment: .leading)
            .frame(maxWidth: .infinity)
        }
        .scrollBounceBehavior(.basedOnSize)
        .foregroundStyle(.inkPrimary)
    }
}

/// `SheetTile`'s face, for a picker that brings its own button.
private struct ChoosePhotoTile: View {
    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            Image(systemName: Symbol.photo).plateFont(.action).frame(minHeight: 26)
            Spacer(minLength: Spacing.s)
            Text("Choose a Photo").plateFont(.detailStrong)
        }
        .frame(maxWidth: .infinity, minHeight: 64, maxHeight: .infinity, alignment: .leading)
        .padding(PlateMetrics.padding)
        .plateSurface()
    }
}

/// The digits under a barcode, or a label's own words.
struct ManualEntrySheet: View {
    @Bindable var presenter: BarcodeScannerPresenter

    @FocusState private var isTyping: Bool

    private var isBarcode: Bool { presenter.scanningMode == .barcode }

    var body: some View {
        SheetFrame {
            Text(isBarcode ? "Type the Barcode" : "Type the Label").plateFont(.title).accessibilityAddTraits(.isHeader)
            TextField(
                isBarcode ? "Barcode number" : "Label text",
                text: $presenter.manualEntryText,
                axis: isBarcode ? .horizontal : .vertical
            )
            .plateFont(isBarcode ? .figure : .body)
            .keyboardType(isBarcode ? .numberPad : .default)
            .lineLimit(isBarcode ? 1...1 : 4...10)
            .focused($isTyping)
            .padding(PlateMetrics.padding)
            .plateSurface()
            Text(isBarcode
                ? "Type the barcode digits printed under the bars."
                : "Type the nutrition table as it appears on the packaging.")
                .plateFont(.detail)
                .foregroundStyle(.inkSecondary)
        }
        .footAction(
            isBarcode ? String(localized: "Look It Up") : String(localized: "Read It"),
            isEnabled: !presenter.manualEntryText.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty,
            action: presenter.onManualEntrySubmitted
        )
        .onAppear { isTyping = true }
    }
}
#endif
