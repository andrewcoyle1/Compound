#if !targetEnvironment(macCatalyst)
import PhotosUI
import VisionKit
#endif
import SwiftUI

struct BarcodeScannerDelegate {
    var onFoodFound: ((FoodModel) -> Void)?
    var onBarcodeScanned: ((String) -> Void)?
    /// Reads a nutrition label and nothing else, and hands back what it says, not yet saved.
    var onLabelRead: ((FoodModel) -> Void)?
    /// Goes on to a quick add. `nil` where nothing is being logged.
    var onJustCalories: (() -> Void)?
    /// Called as it turns to a label, and back to a barcode.
    var onReadsLabel: ((Bool) -> Void)?
    /// It has what it was opened for, or was closed without: whoever shows it takes it away.
    var onClose: (() -> Void)?
    /// Goes on scanning after a food was found, in place of closing.
    var staysOpen: Bool = false
    var eventParameters: [String: Any]? { nil }
}

#if !targetEnvironment(macCatalyst)
/// Reads a barcode or a label in a screen's foot card, and says what to do when it finds nothing or can't be used.
struct BarcodeScannerView: View {

    @State var presenter: BarcodeScannerPresenter
    let delegate: BarcodeScannerDelegate

    @Environment(\.showsSampleCamera) private var showsSample
    @State private var isChoosingPhoto = false
    @State private var pickedPhoto: PhotosPickerItem?

    private var isUnknown: Bool {
        presenter.unknownBarcode != nil && presenter.scanningMode == .barcode && !presenter.isLookingUpBarcode
    }

    private var hasCamera: Bool {
        showsSample || presenter.cameraAccess == .authorized || presenter.cameraAccess == .notDetermined
    }

    var body: some View {
        VStack(spacing: Spacing.m) {
            if presenter.scanningMode == .label, hasCamera {
                LabelBar(presenter: presenter).transition(.opacity)
            }
            if isUnknown {
                UnknownBarcodeView(presenter: presenter)
            } else if hasCamera {
                camera
            } else {
                NoCameraView(presenter: presenter, onChoosePhoto: choosePhoto)
            }
        }
        .task {
            await presenter.onCameraNeeded(isSupported: DataScannerViewController.isSupported)
        }
        .onChange(of: presenter.scannedCode) { _, newValue in
            guard let code = newValue, presenter.scanningMode == .barcode else { return }
            presenter.onBarcodeDetected(code)
        }
        .photosPicker(isPresented: $isChoosingPhoto, selection: $pickedPhoto, matching: .images)
        .onChange(of: pickedPhoto) { _, picked in
            guard let picked else { return }
            pickedPhoto = nil
            Task {
                // Silent: a photo that can't be opened has nothing to read.
                guard let data = try? await picked.loadTransferable(type: Data.self), let image = UIImage(data: data) else { return }
                await presenter.onPhotoPicked(image)
            }
        }
        .sheet(isPresented: $presenter.isEnteringManually) { ManualEntrySheet(presenter: presenter) }
        .onAppear { presenter.onViewAppear(delegate: delegate) }
        .onDisappear { presenter.onViewDisappear(delegate: delegate) }
    }

    private func choosePhoto() { isChoosingPhoto = true }

    // MARK: - The camera

    private var camera: some View {
        CameraPanel(
            onClose: presenter.onDismissPressed,
            onLibrary: choosePhoto,
            feed: { feed },
            menu: { menu },
            control: { ScannerStatus(presenter: presenter) }
        )
    }

    private var feed: some View {
        ZStack {
            if showsSample {
                SampleScene(subject: presenter.scanningMode == .barcode ? .barcode : .label)
            } else if presenter.cameraAccess == .authorized {
                BarcodeScanner(
                    isScanning: $presenter.isScanning,
                    scannedCode: $presenter.scannedCode,
                    recognizedDataTypes: $presenter.recognisedTypes,
                    scanningMode: presenter.scanningMode,
                    isRead: presenter.isRead
                )
                // The camera reads one kind of thing for as long as it lives.
                .id(presenter.scanningMode)
            }
            CameraBrackets(size: presenter.scanningMode == .barcode ? CGSize(width: 230, height: 140) : CGSize(width: 220, height: 190))
                // Clear of the words at the foot, on a short screen too.
                .padding(.vertical, PlateMetrics.target + CameraMetrics.edge)
                .id(presenter.scanningMode)
        }
    }

    @ViewBuilder
    private var menu: some View {
        if presenter.isTorchAvailable {
            Button(
                presenter.isTorchOn ? "Turn off flashlight" : "Turn on flashlight",
                systemImage: presenter.isTorchOn ? "flashlight.off.fill" : "flashlight.on.fill",
                action: presenter.onTorchPressed
            )
        }
        Button("Type It In", systemImage: Symbol.keypad, action: presenter.onManualEntryPressed)
        if presenter.readsBoth {
            if presenter.scanningMode == .barcode {
                Button("Scan the Label", systemImage: Symbol.camera) { presenter.onModePressed(.label) }
            } else {
                Button("Scan a Barcode", systemImage: Symbol.barcode) { presenter.onModePressed(.barcode) }
            }
        }
    }
}

/// What reading a label does, and the button for it.
private struct LabelBar: View {
    let presenter: BarcodeScannerPresenter

    @Environment(\.dynamicTypeSize) private var dynamicTypeSize

    var body: some View {
        // Beside large words the button would leave them a word to a line.
        let layout = dynamicTypeSize.isAccessibilitySize
            ? AnyLayout(VStackLayout(alignment: .leading, spacing: Spacing.s))
            : AnyLayout(HStackLayout(spacing: Spacing.m))
        layout {
            VStack(alignment: .leading, spacing: Spacing.xxs) {
                Text("Read the Label").plateFont(.plateTitle).accessibilityAddTraits(.isHeader)
                Text("Google’s AI reads it. We don’t store it.")
                    .plateFont(.note)
                    .foregroundStyle(.inkSecondary)
                    // Never cut short, however tall the camera is.
                    .fixedSize(horizontal: false, vertical: true)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            Button("Read") { Task { await presenter.onParseLabelPressed() } }
                .buttonStyle(.platePrimary)
                .disabled(presenter.scannedCode == nil || presenter.isParsingLabel)
                .accessibilityLabel("Read This Label")
        }
        .foregroundStyle(.inkPrimary)
    }
}

/// What to point at, what it is waiting for, or what went wrong.
private struct ScannerStatus: View {
    let presenter: BarcodeScannerPresenter

    var body: some View {
        if presenter.isLookingUpBarcode {
            waiting("Looking up product…")
        } else if presenter.isParsingLabel {
            waiting("Reading the label…")
        } else if let error = presenter.barcodeError {
            problem(error, retry: "Try Again", action: presenter.onRetryPressed)
        } else if let error = presenter.labelError {
            problem(error, retry: "Scan Again", action: presenter.onRescanPressed)
        } else {
            CameraPill {
                Text(presenter.scanningMode == .barcode ? "Point at a barcode" : "Point at the nutrition table")
                    .multilineTextAlignment(.center)
            }
        }
    }

    private func waiting(_ words: LocalizedStringKey) -> some View {
        CameraPill {
            MarkLoader(style: .eaten)
            Text(words)
        }
    }

    private func problem(_ words: String, retry: LocalizedStringKey, action: @escaping () -> Void) -> some View {
        VStack(spacing: Spacing.m) {
            Text(verbatim: words).plateFont(.detail).multilineTextAlignment(.center)
            PlateButtonPair {
                Button(retry, action: action)
                Button("Type It In", action: presenter.onTypeItInPressed)
            }
            .buttonStyle(.plateQuietWide)
        }
        .foregroundStyle(.inkPrimary)
        .padding(Spacing.m)
        .background(Color.surface, in: .rect(cornerRadius: PlateMetrics.footRadius, style: .continuous))
        .padding(.horizontal, CameraMetrics.edge)
    }
}

// MARK: - BarcodeScanner (UIViewControllerRepresentable)

struct BarcodeScanner: UIViewControllerRepresentable {
    @Binding var isScanning: Bool
    @Binding var scannedCode: String?
    @Binding var recognizedDataTypes: Set<DataScannerViewController.RecognizedDataType>
    var scanningMode: ScanningMode
    /// Whether a code has been dealt with, and is to be looked past.
    var isRead: (String) -> Bool

    func makeUIViewController(context: Context) -> DataScannerViewController {
        let controller = DataScannerViewController(
            recognizedDataTypes: recognizedDataTypes,
            qualityLevel: .balanced,
            recognizesMultipleItems: false,
            isHighFrameRateTrackingEnabled: true,
            isPinchToZoomEnabled: true,
            isGuidanceEnabled: false,
            isHighlightingEnabled: true
        )
        controller.delegate = context.coordinator
        return controller
    }

    func updateUIViewController(_ uiViewController: DataScannerViewController, context: Context) {
        context.coordinator.parent = self
        if isScanning {
            try? uiViewController.startScanning()
        } else {
            uiViewController.stopScanning()
        }
    }

    func makeCoordinator() -> Coordinator {
        Coordinator(self)
    }

    class Coordinator: NSObject, DataScannerViewControllerDelegate {
        var parent: BarcodeScanner

        init(_ parent: BarcodeScanner) {
            self.parent = parent
        }

        func dataScanner(
            _ dataScanner: DataScannerViewController,
            didAdd addedItems: [RecognizedItem],
            allItems: [RecognizedItem]
        ) {
            switch parent.scanningMode {
            case .barcode:
                guard let item = addedItems.first,
                      case let .barcode(barcode) = item,
                      let payload = barcode.payloadStringValue,
                      !parent.isRead(payload) else { return }
                parent.scannedCode = payload
                parent.isScanning = false
            case .label:
                let text = allItems.compactMap { item -> String? in
                    if case let .text(textItem) = item { return textItem.transcript }
                    return nil
                }.joined(separator: "\n")
                guard !text.isEmpty else { return }
                parent.scannedCode = text
                // Don't stop scanning — user triggers analysis manually
            }
        }
    }
}

#endif

// MARK: - CoreBuilder

extension CoreBuilder {

    /// The scanner for a screen's foot card. A Mac has none.
    @ViewBuilder
    func barcodeScannerView(router: AnyRouter, delegate: BarcodeScannerDelegate) -> some View {
#if !targetEnvironment(macCatalyst)
        BarcodeScannerView(
            presenter: BarcodeScannerPresenter(
                interactor: interactor,
                router: CoreRouter(router: router, builder: self),
                delegate: delegate
            ),
            delegate: delegate
        )
#endif
    }
}

// MARK: - Preview

#if !targetEnvironment(macCatalyst)
private struct ScannerPreview: View {
    let delegate: BarcodeScannerDelegate

    var body: some View {
        let builder = CoreBuilder(interactor: CoreInteractor(container: DevPreview.shared.container()))
        RouterView { router in
            Color.canvas.footCard { builder.barcodeScannerView(router: router, delegate: delegate) }
        }
    }
}

#Preview("Barcode") {
    ScannerPreview(delegate: BarcodeScannerDelegate()).environment(\.showsSampleCamera, true)
}
#Preview("Label") {
    ScannerPreview(delegate: BarcodeScannerDelegate(onLabelRead: { _ in })).environment(\.showsSampleCamera, true)
}
#Preview("No Camera") {
    ScannerPreview(delegate: BarcodeScannerDelegate())
}
#endif
