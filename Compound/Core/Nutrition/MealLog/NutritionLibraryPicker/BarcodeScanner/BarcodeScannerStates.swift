//
//  BarcodeScannerStates.swift
//  Compound
//
//  What the scanner shows in place of the camera, and typing in what it can't read.
//

#if !targetEnvironment(macCatalyst)
import SwiftUI

/// A barcode nobody has added a product for, or not its figures. Made once, it is found from then on.
struct UnknownBarcodeView: View {
    let presenter: BarcodeScannerPresenter

    var body: some View {
        CameraNotice(title: title, explanation: explanation, onClose: presenter.onDismissPressed) {
            PlateGrid(columns: 2) {
                SheetTile(title: "Scan the Label", symbol: Symbol.camera, action: presenter.onScanLabelPressed)
                    .settles(0)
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
    }

    private var title: Text {
        presenter.productWithoutFigures.map { Text(verbatim: $0.name) } ?? Text("New to Us")
    }

    private var explanation: Text {
        presenter.productWithoutFigures == nil
            ? Text("Do this once, and next time it scans.")
            : Text("Nobody has added its calories yet. Do this once, and next time it scans.")
    }
}

/// The camera is off, or there is none. A barcode can still be typed, or read from a photo.
struct NoCameraView: View {
    let presenter: BarcodeScannerPresenter
    let onChoosePhoto: () -> Void

    private var isOff: Bool { presenter.cameraAccess == .denied }

    var body: some View {
        CameraNotice(
            title: Text(isOff ? "Camera Is Off" : "No Scanner Here"),
            explanation: Text(isOff
                ? "Turn it on in Settings to scan. Until then, there are other ways."
                : "This device can’t scan with its camera, but there are other ways."),
            onClose: presenter.onDismissPressed
        ) {
            if isOff { OpenSettingsButton(action: presenter.onOpenSettingsPressed) }
            PlateGrid(columns: 2) {
                SheetTile(
                    title: presenter.scanningMode == .barcode ? "Type the Barcode" : "Type the Label",
                    symbol: Symbol.keypad,
                    action: presenter.onManualEntryPressed
                )
                SheetTile(title: "Choose a Photo", symbol: Symbol.photo, action: onChoosePhoto)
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
