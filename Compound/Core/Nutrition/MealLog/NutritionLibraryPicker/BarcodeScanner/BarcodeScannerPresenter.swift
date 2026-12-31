#if !targetEnvironment(macCatalyst)
import AVFoundation
import SwiftUI
import VisionKit

@Observable
@MainActor
class BarcodeScannerPresenter {

    private let interactor: BarcodeScannerInteractor
    private let router: BarcodeScannerRouter

    /// Set when the caller wants the digits and nothing else, as Create Food does. The scanner
    /// then hands the code straight back and closes, with no product lookup: the usual reason to
    /// create a food is that the lookup would not find it.
    private let onBarcodeScanned: ((String) -> Void)?
    /// A found product goes straight on to its amount, on whoever opened this.
    private let onFoodFound: ((FoodModel) -> Void)?
    /// Takes what a label says as it was read, to be checked where it is going.
    private let onLabelRead: ((FoodModel) -> Void)?
    private let onJustCalories: (() -> Void)?
    private let onReadsLabel: ((Bool) -> Void)?
    private let onClose: (() -> Void)?
    /// Goes on to the next one after a scan.
    private let staysOpen: Bool
    /// The camera has been closed, so an answer that is still on its way is no longer wanted.
    private var isGone = false

    var returnsBarcodeOnly: Bool { onBarcodeScanned != nil }
    /// Whether it can read either, and so needs the choice.
    var readsBoth: Bool { onBarcodeScanned == nil && onLabelRead == nil }
    var offersJustCalories: Bool { onJustCalories != nil }

    /// Whether the camera can be shown, and if not, why not.
    private(set) var cameraAccess: CameraAccess = .notDetermined

    var isScanning: Bool = false
    var scannedCode: String?

    var scanningMode: ScanningMode = .barcode
    var recognisedTypes: Set<DataScannerViewController.RecognizedDataType> = [.barcode()]

    // MARK: Label scanning state
    private(set) var isParsingLabel: Bool = false
    private(set) var parsedIngredient: FoodModel?
    private(set) var labelError: String?

    // MARK: Barcode lookup state
    private(set) var isLookingUpBarcode: Bool = false
    private(set) var barcodeError: String?
    /// A barcode nobody has added a product for yet. It is kept for the food made for it, so that the next
    /// scan finds it.
    private(set) var unknownBarcode: String?
    /// The product behind `unknownBarcode` when Open Food Facts has it with no calories. It isn't kept as it is:
    /// it would log as nothing, now and at every later scan.
    private(set) var productWithoutFigures: FoodModel?

    /// The code the current result was produced from. The view feeds every `scannedCode` change
    /// back into `onBarcodeDetected`, so a typed barcode — which sets the code and calls through
    /// itself — would otherwise be looked up twice and filed in the library twice, each copy under
    /// its own id. Cleared by `onRescanPressed`, so the same code can be tried again deliberately.
    private var resolvedBarcode: String?

    // MARK: Manual entry
    var isEnteringManually: Bool = false
    var manualEntryText: String = ""
    private(set) var isTorchOn: Bool = false

    /// The scanner owns the capture session, so the torch is driven straight on the device rather
    /// than through it. Simulators and iPads without a torch report no support and are left alone.
    var isTorchAvailable: Bool {
        AVCaptureDevice.default(for: .video)?.hasTorch ?? false
    }

    private let photoReader: PhotoReader

    init(
        interactor: BarcodeScannerInteractor,
        router: BarcodeScannerRouter,
        delegate: BarcodeScannerDelegate,
        photoReader: PhotoReader = PhotoReader()
    ) {
        self.interactor = interactor
        self.router = router
        self.photoReader = photoReader
        self.onBarcodeScanned = delegate.onBarcodeScanned
        self.onFoodFound = delegate.onFoodFound
        self.onLabelRead = delegate.onLabelRead
        self.onJustCalories = delegate.onJustCalories
        self.onReadsLabel = delegate.onReadsLabel
        self.onClose = delegate.onClose
        self.staysOpen = delegate.staysOpen
        if delegate.onLabelRead != nil {
            scanningMode = .label
            recognisedTypes = ScanningMode.label.recognisedTypes
        }
    }

    func onViewAppear(delegate: BarcodeScannerDelegate) {
        interactor.trackScreenEvent(event: Event.onAppear(delegate: delegate))
        isGone = false
        isScanning = true
    }

    /// Asks for the camera the first time the scanner is opened. `isSupported` is the device's own
    /// answer, passed in so that "cannot" and "may not" stay two different states.
    func onCameraNeeded(isSupported: Bool) async {
        cameraAccess = await interactor.resolveCameraAccess(isSupported: isSupported)
        if cameraAccess == .denied {
            interactor.trackEvent(event: Event.onCameraDenied)
        }
    }

    func onOpenSettingsPressed() {
        interactor.trackEvent(event: Event.onOpenSettings)
        interactor.openAppSettings()
    }

    func onViewDisappear(delegate: BarcodeScannerDelegate) {
        interactor.trackEvent(event: Event.onDisappear(delegate: delegate))
        isGone = true
        isScanning = false
    }

    func onTorchPressed() {
        guard let device = AVCaptureDevice.default(for: .video), device.hasTorch else { return }
        do {
            try device.lockForConfiguration()
            defer { device.unlockForConfiguration() }
            let turnOn = !isTorchOn
            device.torchMode = turnOn ? .on : .off
            isTorchOn = turnOn
        } catch {
            interactor.trackEvent(event: Event.onTorchFail(error: error))
        }
    }

    func onManualEntryPressed() {
        // Typing a barcode or label is the fallback when the camera cannot read it, so prefill
        // whatever it did manage to catch.
        manualEntryText = scannedCode ?? ""
        isEnteringManually = true
    }

    /// Feeds typed input down the same path the camera uses, so a manual barcode is looked up and
    /// manual label text is parsed exactly as a scan would be.
    func onManualEntrySubmitted() {
        let text = manualEntryText.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !text.isEmpty else { return }
        isEnteringManually = false

        switch scanningMode {
        case .barcode:
            // Typed on purpose, it counts even when it is the one just read.
            resolvedBarcode = nil
            onBarcodeDetected(text)
        case .label:
            scannedCode = text
            Task { await onParseLabelPressed() }
        }
    }

    // MARK: Label mode actions

    func onParseLabelPressed() async {
        guard let text = scannedCode, !text.isEmpty, !isParsingLabel,
              interactor.ensureOnline(or: router) else { return }
        isParsingLabel = true
        labelError = nil
        parsedIngredient = nil
        interactor.trackEvent(event: Event.onParseLabel)

        do {
            let json = try await interactor.analyzeNutritionLabel(text: text)
            let decoded = try JSONDecoder().decode(NutritionLabelResponse.self, from: Data(json.utf8))
            let food = decoded.toFood(
                authorId: interactor.currentUser?.userId,
                barcode: unknownBarcode,
                product: productWithoutFigures
            )
            parsedIngredient = food
            interactor.trackEvent(event: Event.parseLabelSuccess)
            interactor.playHaptic(option: .success)
            handOn(label: food)
        } catch {
            labelError = String(localized: "Couldn't read this label. Hold the camera steady and try again, or enter it manually.")
            interactor.playHaptic(option: .error)
            interactor.trackEvent(event: Event.onLabelError(message: error.localizedDescription))
        }
        isParsingLabel = false
    }

    /// What a label says is checked before it is kept: here, or by whoever asked for it.
    private func handOn(label food: FoodModel) {
        guard !isGone else { return }
        guard let onLabelRead else {
            make(CreateFoodDelegate(label: food))
            return
        }
        onLabelRead(food)
        close()
    }

    // MARK: A product nobody has added

    /// Its label, with the barcode kept for the food that comes of it.
    func onScanLabelPressed() {
        interactor.playHaptic(option: .selection)
        let barcode = unknownBarcode
        let product = productWithoutFigures
        scanningMode = .label
        recognisedTypes = scanningMode.recognisedTypes
        startOver()
        unknownBarcode = barcode
        productWithoutFigures = product
        onReadsLabel?(true)
    }

    /// The camera reads one kind of thing at a time. This points it at the other.
    func onModePressed(_ mode: ScanningMode) {
        scanningMode = mode
        onScanningModeChanged()
    }

    func onTypeItInPressed() {
        make(CreateFoodDelegate(
            name: productWithoutFigures?.name ?? "",
            brandName: productWithoutFigures?.brandName ?? "",
            barcode: unknownBarcode
        ))
    }

    /// A food made for what was scanned goes on once its screen has gone: what it goes on to can be another one,
    /// and two can't be on their way at once.
    private func make(_ delegate: CreateFoodDelegate) {
        var delegate = delegate
        var made: FoodModel?
        delegate.onSaved = { made = $0 }
        delegate.onDidDismiss = { [weak self] in
            if let made { self?.found(made) }
        }
        router.showCreateFoodView(delegate: delegate)
    }

    /// Some things have next to none, such as water or a spice.
    func onUseWithoutFiguresPressed() {
        guard let product = productWithoutFigures, parsedIngredient == nil else { return }
        parsedIngredient = product
        Task {
            await keep(product)
            found(product)
        }
    }

    /// Caching the looked-up food is a side effect; the scan itself still succeeds.
    private func keep(_ food: FoodModel) async {
        do {
            try await interactor.saveFood(food.withAuthorId(interactor.currentUser?.userId ?? ""))
        } catch {
            interactor.trackEvent(event: Event.cacheFoodFail(error: error))
        }
    }

    func onJustCaloriesPressed() {
        onJustCalories?()
    }

    // MARK: A photo in place of the camera

    /// A barcode if there is one in it, and otherwise the words of a label.
    func onPhotoPicked(_ image: UIImage) async {
        if onLabelRead == nil, let code = await photoReader.barcode(image) {
            if scanningMode != .barcode {
                scanningMode = .barcode
                recognisedTypes = scanningMode.recognisedTypes
                onReadsLabel?(false)
            }
            onBarcodeDetected(code)
            return
        }
        let text = returnsBarcodeOnly ? nil : await photoReader.text(image)
        guard let text, !text.isEmpty else {
            interactor.playHaptic(option: .error)
            router.showSimpleAlert(
                title: String(localized: "Nothing to Read"),
                subtitle: String(localized: "There is no barcode or nutrition label in that photo.")
            )
            return
        }
        scanningMode = .label
        recognisedTypes = scanningMode.recognisedTypes
        onReadsLabel?(true)
        scannedCode = text
        await onParseLabelPressed()
    }

    /// The mode picker changed: point the scanner at the new kind of data and start over.
    func onScanningModeChanged() {
        guard recognisedTypes != scanningMode.recognisedTypes else { return }
        interactor.playHaptic(option: .selection)
        recognisedTypes = scanningMode.recognisedTypes
        onRescanPressed()
        onReadsLabel?(scanningMode == .label)
    }

    func onRescanPressed() {
        startOver()
    }

    /// The same barcode once more, after no answer.
    func onRetryPressed() {
        guard let code = scannedCode else { return startOver() }
        resolvedBarcode = nil
        onBarcodeDetected(code)
    }

    private func startOver() {
        unknownBarcode = nil
        productWithoutFigures = nil
        scannedCode = nil
        resolvedBarcode = nil
        parsedIngredient = nil
        labelError = nil
        barcodeError = nil
        isLookingUpBarcode = false
        isScanning = true
    }

    func onBarcodeDetected(_ code: String) {
        guard resolvedBarcode != code else { return }
        resolvedBarcode = code
        scannedCode = code
        interactor.trackEvent(event: Event.onBarcodeDetected(code: code))
        if let onBarcodeScanned {
            interactor.playHaptic(option: .success)
            onBarcodeScanned(code)
            close()
            return
        }
        isLookingUpBarcode = true
        barcodeError = nil
        unknownBarcode = nil
        productWithoutFigures = nil
        parsedIngredient = nil
        Task {
            defer { isLookingUpBarcode = false }
            do {
                if let local = interactor.findLocalFood(withBarcode: code) {
                    interactor.trackEvent(event: Event.lookupBarcodeSuccess(source: "library"))
                    found(local)
                    return
                }
                // `resolvedBarcode` stays set, so the camera seeing the code again does not repeat it.
                guard interactor.ensureOnline(or: router) else { return }
                let food = try await interactor.lookupBarcode(code)
                interactor.trackEvent(event: Event.lookupBarcodeSuccess(source: "open_food_facts"))
                guard food.calories != nil else {
                    productWithoutFigures = food
                    unknownBarcode = code
                    interactor.playHaptic(option: .warning)
                    interactor.trackEvent(event: Event.onProductWithoutFigures)
                    return
                }
                await keep(food)
                found(food)
            } catch {
                // Open Food Facts answers a burst of lookups with a 429 page, which used to read as
                // "not found" and send people off to re-enter a barcode that was fine.
                if (error as? OFFError) == .productNotFound {
                    unknownBarcode = code
                } else {
                    barcodeError = String(localized: "Couldn't reach Open Food Facts. Try again in a moment.")
                }
                interactor.playHaptic(option: .error)
                interactor.trackEvent(event: Event.onBarcodeError(message: error.localizedDescription))
            }
        }
    }

    func onDismissPressed() {
        close()
    }

    /// Hands the food back to whoever opened this, and goes or waits for the next one.
    private func found(_ food: FoodModel) {
        guard !isGone else { return }
        parsedIngredient = food
        interactor.playHaptic(option: .success)
        onFoodFound?(food)
        if staysOpen { scanNext() } else { close() }
    }

    /// The code just read is still in front of the camera, and isn't read again until another one is.
    private func scanNext() {
        let last = resolvedBarcode
        if scanningMode != .barcode {
            scanningMode = .barcode
            recognisedTypes = scanningMode.recognisedTypes
            onReadsLabel?(false)
        }
        let food = parsedIngredient
        startOver()
        parsedIngredient = food
        resolvedBarcode = last
    }

    /// Whether the camera has read this one already, and should look past it.
    func isRead(_ code: String) -> Bool { resolvedBarcode == code }

    private func close() {
        onClose?()
    }
}

extension BarcodeScannerPresenter {

    enum Event: LoggableEvent {
        case onAppear(delegate: BarcodeScannerDelegate)
        case onDisappear(delegate: BarcodeScannerDelegate)
        case onParseLabel
        case onLabelError(message: String)
        case onBarcodeDetected(code: String)
        case onBarcodeError(message: String)
        case onTorchFail(error: Error)
        case parseLabelSuccess
        case lookupBarcodeSuccess(source: String)
        case onProductWithoutFigures
        case cacheFoodFail(error: Error)
        case onCameraDenied
        case onOpenSettings

        var eventName: String {
            switch self {
            case .onAppear:           return "BarcodeScannerView_Appear"
            case .onDisappear:        return "BarcodeScannerView_Disappear"
            case .onParseLabel:       return "BarcodeScanner_ParseLabel"
            case .onLabelError:       return "BarcodeScanner_LabelError"
            case .onBarcodeDetected:  return "BarcodeScanner_BarcodeDetected"
            case .onBarcodeError:     return "BarcodeScanner_BarcodeError"
            case .onTorchFail:        return "BarcodeScanner_TorchFail"
            case .parseLabelSuccess:      return "BarcodeScannerView_ParseLabel_Success"
            case .lookupBarcodeSuccess:   return "BarcodeScannerView_LookupBarcode_Success"
            case .onProductWithoutFigures: return "BarcodeScanner_ProductWithoutFigures"
            case .cacheFoodFail:          return "BarcodeScannerView_CacheFood_Fail"
            case .onCameraDenied:     return "BarcodeScanner_CameraDenied"
            case .onOpenSettings:     return "BarcodeScanner_OpenSettings"
            }
        }

        var parameters: [String: Any]? {
            switch self {
            case .onAppear(let delegate), .onDisappear(let delegate):
                return delegate.eventParameters
            case .onLabelError(let message):
                return ["error": message]
            case .onBarcodeDetected(let code):
                return ["code": code]
            case .onBarcodeError(let message):
                return ["error": message]
            case .onTorchFail(let error), .cacheFoodFail(let error):
                return error.eventParameters
            case .lookupBarcodeSuccess(let source):
                return ["source": source]
            default:
                return nil
            }
        }

        var type: LogType {
            switch self {
            case .onLabelError, .onBarcodeError, .onTorchFail: return .severe
            case .cacheFoodFail:                  return .warning
            default:                              return .analytic
            }
        }
    }
}

enum ScanningMode: String, CaseIterable, Identifiable {
    var id: String { self.rawValue }
    case barcode
    case label

    var title: String {
        switch self {
        case .barcode: return String(localized: "Barcode")
        case .label:   return String(localized: "Label")
        }
    }

    var recognisedTypes: Set<DataScannerViewController.RecognizedDataType> {
        switch self {
        case .barcode: return [.barcode()]
        case .label:   return [.text()]
        }
    }
}

// MARK: - NutritionLabelResponse

private struct NutritionLabelResponse: Decodable {
    let name: String
    let measurementMethod: String?
    let calories: Double?
    let protein: Double?
    let carbs: Double?
    let fatTotal: Double?
    let fatSaturated: Double?
    let fiber: Double?
    let sugar: Double?
    let sodiumMg: Double?
    let potassiumMg: Double?
    let calciumMg: Double?
    let ironMg: Double?

    /// A product already known by name keeps it: a label's own words are mostly its table.
    func toFood(authorId: String?, barcode: String?, product: FoodModel?) -> FoodModel {
        let method: MeasurementMethod = measurementMethod == "volume" ? .volume : .weight
        let now = Date()
        var nutrients: NutrientMap = NutrientMap()
        func set(_ key: NutrientKey, _ value: Double?) {
            if let val = value { nutrients[key] = val }
        }
        set(.calories, calories)
        set(.protein, protein)
        set(.carbs, carbs)
        set(.fatTotal, fatTotal)
        set(.fatSaturated, fatSaturated)
        set(.fiber, fiber)
        set(.sugar, sugar)
        set(.sodiumMg, sodiumMg)
        set(.potassiumMg, potassiumMg)
        set(.calciumMg, calciumMg)
        set(.ironMg, ironMg)
        return FoodModel(
            ingredientId: UUID().uuidString,
            authorId: authorId,
            name: product?.name ?? name,
            brandName: product?.brandName,
            measurementMethod: method,
            nutrients: nutrients,
            barcode: barcode,
            dateCreated: now,
            dateModified: now
        )
    }
}
#endif
