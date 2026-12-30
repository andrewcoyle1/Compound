#if !targetEnvironment(macCatalyst)
import PhotosUI
import SwiftUI
import VisionKit
#endif

struct BarcodeScannerDelegate {
    var onFoodFound: ((FoodModel) -> Void)?
    var onBarcodeScanned: ((String) -> Void)?
    /// Reads a nutrition label and nothing else, and hands back what it says, not yet saved.
    var onLabelRead: ((FoodModel) -> Void)?
    /// Goes on to a quick add. `nil` where nothing is being logged.
    var onJustCalories: (() -> Void)?
    /// Called once the scanner has gone, for a screen that opens another one with what it found: two of them
    /// can't be on their way at once.
    var onDidDismiss: (() -> Void)?
    /// Set by the food picker, which shows the scanner as one of its modes: the picker logs the
    /// screen, so the scanner logs its own Appear and Disappear only when it is routed on its own.
    var isEmbedded: Bool = false
    var eventParameters: [String: Any]? { nil }
}

#if !targetEnvironment(macCatalyst)
/// A dark stage for the camera, and what to do when it finds nothing or can't be used.
struct BarcodeScannerView: View {

    @State var presenter: BarcodeScannerPresenter
    let delegate: BarcodeScannerDelegate

    @State private var pickedPhoto: PhotosPickerItem?

    /// Inside the food picker the scanner is one mode of a screen that already has a title and a
    /// way out. Opened on its own it is a sheet and needs both.
    var body: some View {
        if delegate.isEmbedded {
            scanner
        } else {
            scanner
                .navigationTitle(presenter.scanningMode == .barcode ? Text("Scan Barcode") : Text("Nutrition Label"))
                .navigationBarTitleDisplayMode(.inline)
                .toolbar {
                    ToolbarItem(placement: .cancellationAction) {
                        Button(role: .close) { presenter.onDismissPressed() }
                    }
                }
        }
    }

    private var scanner: some View {
        ZStack {
            if presenter.unknownBarcode != nil, presenter.scanningMode == .barcode, !presenter.isLookingUpBarcode {
                UnknownBarcodeView(presenter: presenter)
            } else {
                switch presenter.cameraAccess {
                case .authorized: camera
                // The system alert is on screen, or about to be.
                case .notDetermined: Color.canvas
                case .denied, .unsupported: NoCameraView(presenter: presenter, pickedPhoto: $pickedPhoto)
                }
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(Color.canvas)
        .task {
            await presenter.onCameraNeeded(isSupported: DataScannerViewController.isSupported)
        }
        .onChange(of: presenter.scanningMode) {
            presenter.onScanningModeChanged()
        }
        .onChange(of: presenter.scannedCode) { _, newValue in
            guard let code = newValue, presenter.scanningMode == .barcode else { return }
            presenter.onBarcodeDetected(code)
        }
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

    // MARK: - The camera

    private var camera: some View {
        BarcodeScanner(
            isScanning: $presenter.isScanning,
            scannedCode: $presenter.scannedCode,
            recognizedDataTypes: $presenter.recognisedTypes,
            scanningMode: presenter.scanningMode
        )
        // The camera reads one kind of thing for as long as it lives.
        .id(presenter.scanningMode)
        .ignoresSafeArea(edges: .bottom)
        .overlay(alignment: .top) { controls }
        .safeAreaInset(edge: .bottom, spacing: 0) { foot }
        // Over the camera's picture everything is as it is in the dark.
        .environment(\.colorScheme, .dark)
    }

    private var controls: some View {
        HStack(spacing: Spacing.s) {
            if presenter.readsBoth {
                SegmentPills(options: ScanningMode.allCases, selection: $presenter.scanningMode, title: \.title)
                    .frame(maxWidth: 220)
            }
            Spacer(minLength: 0)
            Button("Type It In", systemImage: Symbol.keypad, action: presenter.onManualEntryPressed)
            if presenter.isTorchAvailable {
                Button(
                    presenter.isTorchOn ? "Turn off flashlight" : "Turn on flashlight",
                    systemImage: presenter.isTorchOn ? "flashlight.on.fill" : "flashlight.off.fill",
                    action: presenter.onTorchPressed
                )
            }
        }
        .buttonStyle(.plateRoundOnCanvas)
        .padding(Spacing.l)
    }

    @ViewBuilder
    private var foot: some View {
        VStack(spacing: Spacing.m) {
            if presenter.isLookingUpBarcode {
                waiting("Looking up product…")
            } else if presenter.isParsingLabel {
                waiting("Reading the label…")
            } else if let error = presenter.barcodeError {
                problem(error, retry: "Try Again", action: presenter.onRetryPressed)
            } else if let error = presenter.labelError {
                problem(error, retry: "Scan Again", action: presenter.onRescanPressed)
            } else if presenter.scanningMode == .label, presenter.scannedCode != nil {
                Button("Read This Label", systemImage: Symbol.coach) {
                    Task { await presenter.onParseLabelPressed() }
                }
                .buttonStyle(.platePrimaryWide)
                Text("The words on it are sent to Google’s AI service and aren’t stored by Compound.")
                    .plateFont(.note)
                    .foregroundStyle(.inkSecondary)
            } else {
                Text(presenter.scanningMode == .barcode ? "Point the camera at a barcode" : "Point the camera at the nutrition table")
                    .plateFont(.action)
                    .frame(minHeight: PlateMetrics.target)
            }
        }
        .foregroundStyle(.inkPrimary)
        .multilineTextAlignment(.center)
        .padding(.horizontal, PlateMetrics.footPadding)
        .padding(.top, Spacing.l)
        .padding(.bottom, Spacing.m)
        .frame(maxWidth: .infinity)
        .background { FootSurface() }
    }

    private func waiting(_ words: LocalizedStringKey) -> some View {
        HStack(spacing: Spacing.s) {
            MarkLoader(style: .eaten)
            Text(words).plateFont(.action)
        }
        .frame(minHeight: PlateMetrics.target)
    }

    private func problem(_ words: String, retry: LocalizedStringKey, action: @escaping () -> Void) -> some View {
        VStack(spacing: Spacing.m) {
            Text(verbatim: words).plateFont(.body)
            HStack(spacing: Spacing.s) {
                Button(retry, action: action)
                Button("Type It In", action: presenter.onTypeItInPressed)
            }
            .buttonStyle(.plateQuietWide)
        }
    }
}

// MARK: - BarcodeScanner (UIViewControllerRepresentable)

struct BarcodeScanner: UIViewControllerRepresentable {
    @Binding var isScanning: Bool
    @Binding var scannedCode: String?
    @Binding var recognizedDataTypes: Set<DataScannerViewController.RecognizedDataType>
    var scanningMode: ScanningMode

    func makeUIViewController(context: Context) -> DataScannerViewController {
        let controller = DataScannerViewController(
            recognizedDataTypes: recognizedDataTypes,
            qualityLevel: .balanced,
            recognizesMultipleItems: false,
            isHighFrameRateTrackingEnabled: true,
            isPinchToZoomEnabled: true,
            isGuidanceEnabled: true,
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
                      let payload = barcode.payloadStringValue else { return }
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

// MARK: - CoreBuilder

extension CoreBuilder {

    func barcodeScannerView(router: AnyRouter, delegate: BarcodeScannerDelegate) -> some View {
        BarcodeScannerView(
            presenter: BarcodeScannerPresenter(
                interactor: interactor,
                router: CoreRouter(router: router, builder: self),
                delegate: delegate
            ),
            delegate: delegate
        )
    }

}

// MARK: CoreRouter

extension CoreRouter {
    
    func showBarcodeScannerView(delegate: BarcodeScannerDelegate) {
        router.showScreen(.sheet, onDidDismiss: { delegate.onDidDismiss?() }) { router in
            builder.barcodeScannerView(router: router, delegate: delegate)
        }
    }
}

// MARK: - Preview

#Preview("Camera") {
    let container = DevPreview.shared.container()
    let interactor = CoreInteractor(container: container)
    let builder = CoreBuilder(interactor: interactor)
    let delegate = BarcodeScannerDelegate()

    return RouterView { router in
        builder.barcodeScannerView(router: router, delegate: delegate)
    }
}

#Preview("New to Us") {
    let builder = CoreBuilder(interactor: CoreInteractor(container: DevPreview.shared.container()))
    RouterView { router in
        let router = CoreRouter(router: router, builder: builder)
        UnknownBarcodeView(presenter: BarcodeScannerPresenter(
            interactor: CoreInteractor(container: DevPreview.shared.container()),
            router: router,
            delegate: BarcodeScannerDelegate(onJustCalories: { })
        ))
    }
}
#endif
