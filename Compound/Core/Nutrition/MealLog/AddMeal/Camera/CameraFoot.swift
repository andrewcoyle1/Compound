//
//  CameraFoot.swift
//  Compound
//
//  The meal logger's foot while a camera is open: one row on what the day has left, over the camera.
//

import SwiftUI

struct CameraFoot<Scanner: View>: View {
    let presenter: AddMealPresenter
    let camera: AddMealPresenter.Camera
    @ViewBuilder let scanner: (BarcodeScannerDelegate) -> Scanner

    var body: some View {
        VStack(spacing: Spacing.m) {
            // A label has a main button of its own, and there is only ever one.
            if !presenter.isReadingLabel {
                row.transition(.opacity)
            }
            switch camera {
            case .barcode:
                scanner(presenter.scannerDelegate)
            case .meal:
                MealCameraPanel(
                    access: presenter.cameraAccess,
                    onPhoto: { photo in Task { await presenter.onPhotoPicked(photo) } },
                    onFailed: presenter.onCameraFailed,
                    onLibrary: presenter.onChoosePhotoPressed,
                    onDescribe: presenter.onDescribePressed,
                    onOpenSettings: presenter.onOpenSettingsPressed,
                    onClose: presenter.onCameraClosed
                )
            }
        }
    }

    @ViewBuilder
    private var row: some View {
        if presenter.settings.showCaloriesRing {
            let figure = presenter.figure
            FootFigure(
                figure: figure.calories.formatted(.number.precision(.fractionLength(0))),
                detail: figure.label,
                method: figure.kind == .eaten ? nil : .calorieAdherenceBand
            ) {
                buttons
            }
        } else {
            HStack(spacing: Spacing.s) {
                Spacer(minLength: 0)
                buttons
            }
        }
    }

    @ViewBuilder
    private var buttons: some View {
        #if !targetEnvironment(macCatalyst)
        Button("Scan Barcode", systemImage: Symbol.barcode, action: presenter.onBarcodePressed)
            .buttonStyle(PlateRoundStyle(isPicked: camera == .barcode))
            .accessibilityAddTraits(camera == .barcode ? .isSelected : [])
        #endif
        Button("Photograph a Meal", systemImage: Symbol.camera, action: presenter.onPhotographPressed)
            .buttonStyle(PlateRoundStyle(isPicked: camera == .meal))
            .accessibilityAddTraits(camera == .meal ? .isSelected : [])
        LogButton(presenter: presenter)
    }
}

/// How much there was of the food just scanned, on the app's own keypad where the camera was.
struct ScannedAmountFoot: View {
    let presenter: AddMealPresenter
    let edit: AmountEdit

    @State private var entry: KeypadEntry

    init(presenter: AddMealPresenter, edit: AmountEdit) {
        self.presenter = presenter
        self.edit = edit
        _entry = State(initialValue: Self.entry(for: edit))
    }

    private static func entry(for edit: AmountEdit) -> KeypadEntry { KeypadEntry(edit.value, fractionDigits: 2, wholeDigits: 5) }

    private var name: String { edit.original.displayName }

    var body: some View {
        VStack(spacing: Spacing.m) {
            AmountTitle(edit: edit)
            HStack(spacing: Spacing.s) {
                Button("Less \(name)", systemImage: Symbol.decrease) { change { $0.nudge(isUp: false) } }
                    .buttonStyle(.plateRound)
                amount.frame(maxWidth: .infinity)
                Button("More \(name)", systemImage: Symbol.add) { change { $0.nudge(isUp: true) } }
                    .buttonStyle(.plateRound)
            }
            Keypad(entry: $entry)
            PlateButtonPair(spacing: PlateMetrics.gap) {
                Button("Scan Another", systemImage: Symbol.barcode, action: presenter.onScanAnotherPressed)
                    .buttonStyle(.plateQuietWide)
                Button("Done", action: presenter.onAmountDone)
                    .buttonStyle(.platePrimaryWide)
            }
        }
        .onChange(of: entry) { _, entry in
            guard !entry.isFresh, entry.value != edit.value else { return }
            presenter.onAmountChanged { $0.set(entry.value) }
        }
    }

    /// Sets another amount than what is typed, which the next digit then replaces.
    private func change(_ change: (inout AmountEdit) -> Void) {
        presenter.onAmountChanged(change)
        if let edit = presenter.editing { entry = Self.entry(for: edit) }
    }

    private var amount: some View {
        HStack(alignment: .firstTextBaseline, spacing: Spacing.xs) {
            Text(verbatim: entry.display())
                .plateFont(.footFigure)
                .monospacedDigit()
                .lineLimit(1)
                .minimumScaleFactor(0.6)
                .contentTransition(.numericText())
                .reducedMotionAnimation(.plate, value: entry)
                .dynamicTypeSize(...DynamicTypeSize.xxLarge)
                .accessibilityLabel("Amount")
                .accessibilityValue(Text(verbatim: "\(entry.display()) \(edit.unitName)"))
            AmountUnitPicker(edit: edit) { name in change { $0.count(in: name) } }
        }
    }
}
