import AVFoundation
import ExpoModulesCore
import ExpoUI
import SwiftUI
import Vision
import VisionKit

enum ScannerMode: String, Enumerable {
  case barcode
  case label
}

final class FoodScannerProps: UIBaseViewProps {
  @Field var mode: ScannerMode = .barcode
  @Field var isScanning: Bool = true
  @Field var isTorchOn: Bool = false
  /// A barcode, once each time scanning starts; or a label's text, twice a second.
  var onRead = EventDispatcher()
  /// "ready", "denied" or "unavailable", and whether there is a flashlight.
  var onStatus = EventDispatcher()
}

/// The live camera reading a product's barcode or its nutrition label, on the device (`BarcodeScannerView` at tag `swift-final`).
struct FoodScannerView: ExpoSwiftUI.View {
  @ObservedObject var props: FoodScannerProps
  @State private var isReady = false

  var body: some View {
    ZStack {
      if isReady {
        DataScanner(mode: props.mode, isScanning: props.isScanning) { props.onRead(["text": $0]) }
          // What it looks for is fixed when it is made.
          .id(props.mode.rawValue)
          .ignoresSafeArea(edges: .bottom)
      } else {
        Color.clear
      }
    }
    .task { await start() }
    // Access can be given in Settings, and the camera is let go in the background.
    .onReceive(NotificationCenter.default.publisher(for: UIApplication.didBecomeActiveNotification)) { _ in
      Task { await start() }
    }
    .onReceive(NotificationCenter.default.publisher(for: UIApplication.didEnterBackgroundNotification)) { _ in
      isReady = false
    }
    .onChange(of: props.isTorchOn) { Torch.set(props.isTorchOn) }
    .onDisappear { Torch.set(false) }
  }

  @MainActor
  private func start() async {
    guard DataScannerViewController.isSupported else {
      props.onStatus(["status": "unavailable", "hasTorch": false])
      return
    }
    let isAllowed = await AVCaptureDevice.requestAccess(for: .video)
    isReady = isAllowed
    props.onStatus(["status": isAllowed ? "ready" : "denied", "hasTorch": Torch.isAvailable])
  }
}

private enum Torch {
  private static var camera: AVCaptureDevice? { AVCaptureDevice.default(for: .video) }
  static var isAvailable: Bool { camera?.hasTorch ?? false }

  static func set(_ isOn: Bool) {
    guard let camera, camera.hasTorch, (try? camera.lockForConfiguration()) != nil else { return }
    camera.torchMode = isOn ? .on : .off
    camera.unlockForConfiguration()
  }
}

private struct DataScanner: UIViewControllerRepresentable {
  let mode: ScannerMode
  let isScanning: Bool
  let onRead: (String) -> Void

  func makeUIViewController(context: Context) -> DataScannerViewController {
    let scanner = DataScannerViewController(
      // Only what is printed on food. A 12-digit American code is read as a 13-digit one.
      recognizedDataTypes: [mode == .barcode ? .barcode(symbologies: [.ean8, .ean13, .upce, .itf14]) : .text()],
      qualityLevel: mode == .barcode ? .balanced : .accurate,
      recognizesMultipleItems: mode == .label,
      isHighFrameRateTrackingEnabled: false,
      isPinchToZoomEnabled: true,
      isGuidanceEnabled: false,
      isHighlightingEnabled: true
    )
    scanner.delegate = context.coordinator
    return scanner
  }

  func updateUIViewController(_ scanner: DataScannerViewController, context: Context) {
    context.coordinator.onRead = onRead
    if isScanning, !scanner.isScanning {
      try? scanner.startScanning()
      if mode == .label { context.coordinator.readLabels(of: scanner) }
    } else if !isScanning, scanner.isScanning {
      scanner.stopScanning()
      context.coordinator.stop()
    }
  }

  static func dismantleUIViewController(_ scanner: DataScannerViewController, coordinator: Coordinator) {
    scanner.stopScanning()
    coordinator.stop()
  }

  func makeCoordinator() -> Coordinator { Coordinator(onRead: onRead) }

  @MainActor
  final class Coordinator: NSObject, DataScannerViewControllerDelegate {
    var onRead: (String) -> Void
    private var reading: Task<Void, Never>?
    private var texts: [RecognizedItem] = []

    init(onRead: @escaping (String) -> Void) { self.onRead = onRead }

    /// A label is all its lines together, so they are handed over as they stand, twice a second.
    func readLabels(of scanner: DataScannerViewController) {
      reading?.cancel()
      texts = []
      reading = Task { [weak self] in
        while !Task.isCancelled {
          try? await Task.sleep(for: .milliseconds(500))
          guard !Task.isCancelled, let self else { return }
          let text = self.texts
            .sorted { ($0.bounds.topLeft.y, $0.bounds.topLeft.x) < ($1.bounds.topLeft.y, $1.bounds.topLeft.x) }
            .compactMap { item -> String? in
              guard case let .text(line) = item else { return nil }
              return line.transcript
            }
            .joined(separator: "\n")
          if !text.isEmpty { self.onRead(text) }
        }
      }
    }

    func stop() {
      reading?.cancel()
      reading = nil
    }

    func dataScanner(_ dataScanner: DataScannerViewController, didAdd addedItems: [RecognizedItem], allItems: [RecognizedItem]) {
      texts = allItems
      for case let .barcode(barcode) in addedItems {
        if let code = barcode.payloadStringValue {
          onRead(code)
          return
        }
      }
    }

    func dataScanner(_ dataScanner: DataScannerViewController, didUpdate updatedItems: [RecognizedItem], allItems: [RecognizedItem]) {
      texts = allItems
    }

    func dataScanner(_ dataScanner: DataScannerViewController, didRemove removedItems: [RecognizedItem], allItems: [RecognizedItem]) {
      texts = allItems
    }
  }
}

/// The text in a photo, read on the device from the top down.
func readText(in photo: URL) throws -> String {
  let request = VNRecognizeTextRequest()
  request.recognitionLevel = .accurate
  request.automaticallyDetectsLanguage = true
  try VNImageRequestHandler(url: photo).perform([request])
  return (request.results ?? []).compactMap { $0.topCandidates(1).first?.string }.joined(separator: "\n")
}
