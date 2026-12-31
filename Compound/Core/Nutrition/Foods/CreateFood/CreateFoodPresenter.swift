//
//  CreateFoodPresenter.swift
//  Compound
//
//  Created by Andrew Coyle on 26/10/2025.
//

import PhotosUI
import SwiftUI

/// A new food, on one screen.
@Observable
@MainActor
class CreateFoodPresenter {

    private let interactor: CreateFoodInteractor
    private let router: CreateFoodRouter

    /// What the keypad is setting, in the order it goes through them.
    enum Field: Hashable, CaseIterable {
        case portion, energy, protein, carbs, fat

        var key: NutrientKey? {
            switch self {
            case .energy, .portion: nil
            case .protein: .protein
            case .carbs: .carbs
            case .fat: .fatTotal
            }
        }
    }

    var draft: CreateFoodDraft
    /// Whether it was filled in from a label, and so wants checking.
    private(set) var isFromLabel: Bool
    private(set) var field: Field = .energy
    var typing: KeypadEntry?
    var isShowingMore = false

    var selectedPhotoItem: PhotosPickerItem?
    var isImagePickerPresented = false
    var isChoosingPicture = false
    private(set) var selectedImageData: Data?

    /// Set while the food is being saved, so a second tap cannot save a second copy.
    private(set) var isSaving = false

    private let onSaved: ((FoodModel) -> Void)?

    init(interactor: CreateFoodInteractor, router: CreateFoodRouter, delegate: CreateFoodDelegate) {
        self.interactor = interactor
        self.router = router
        isFromLabel = delegate.label != nil
        onSaved = delegate.onSaved
        draft = delegate.label.map { CreateFoodDraft(label: $0) } ?? CreateFoodDraft(name: delegate.name, brandName: delegate.brandName)
        if let barcode = delegate.barcode { draft.barcode = barcode }
    }

    func onViewAppear() {
        interactor.trackScreenEvent(event: Event.onAppear)
    }

    func onViewDisappear() {
        interactor.trackEvent(event: Event.onDisappear)
    }

    /// It goes on somewhere from here, once it is saved.
    var isHandedOn: Bool { onSaved != nil }

    var canSave: Bool { draft.isComplete && !isSaving }

    /// What is still missing, in the order it is on the screen.
    var missing: String? {
        if draft.name.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty { return String(localized: "It needs a name.") }
        if (draft.energy ?? 0) <= 0 { return String(localized: "It needs its calories.") }
        if !draft.isComplete { return String(localized: "Say how much one portion is.") }
        return nil
    }

    // MARK: - The figures

    func value(of field: Field) -> Double? {
        switch field {
        case .energy: draft.energy
        case .portion: draft.portionAmount
        case .protein, .carbs, .fat: field.key.flatMap { draft.nutrients[$0] }
        }
    }

    func unit(of field: Field) -> String {
        switch field {
        case .energy: draft.energyUnit.acronym
        case .portion: draft.isPortionLiquid ? "ml" : "g"
        case .protein, .carbs, .fat: "g"
        }
    }

    func onFieldPressed(_ field: Field) {
        guard typing == nil || field != self.field else {
            typing = nil
            return
        }
        open(field)
    }

    private func open(_ field: Field) {
        self.field = field
        typing = KeypadEntry(value(of: field) ?? 0, fractionDigits: field == .energy ? 0 : 1, wholeDigits: field == .energy ? 5 : 4)
    }

    /// Keeps what was typed and goes on to the next figure that is still blank. One that was opened and left
    /// stays blank, and a zero that was typed is a zero.
    func onTypedPressed() {
        guard let typing else { return }
        if !typing.isFresh { set(field, to: typing.value) }
        interactor.playHaptic(option: .selection)
        let fields = Field.allCases.filter { $0 != .portion || draft.basis == .portion }
        let blank = { (field: Field) in self.value(of: field) == nil }
        // A portion's size comes first, and is asked for again at the end: without it nothing can be saved.
        let next = fields.drop { $0 != field }.dropFirst().first(where: blank)
            ?? (field != .portion ? fields.first { $0 == .portion && blank($0) } : nil)
        if let next { open(next) } else { self.typing = nil }
    }

    func onStopTypingPressed() {
        if let typing, !typing.isFresh { set(field, to: typing.value) }
        typing = nil
    }

    func onClearPressed() {
        set(field, to: nil)
        typing = nil
    }

    private func set(_ field: Field, to value: Double?) {
        switch field {
        case .energy: draft.energy = value
        case .portion: draft.portionAmount = value
        case .protein, .carbs, .fat:
            if let key = field.key { draft.nutrients[key] = value }
        }
    }

    func onEnergyUnitPressed() {
        interactor.playHaptic(option: .selection)
        typing = nil
        draft.read(in: draft.energyUnit == .kcal ? .kjoule : .kcal)
    }

    func onBasisChanged() {
        typing = nil
        if draft.basis == .portion, draft.portionAmount == nil { open(.portion) }
    }

    func onPortionUnitPressed(isLiquid: Bool) {
        interactor.playHaptic(option: .selection)
        draft.isPortionLiquid = isLiquid
    }

    func onMorePressed() {
        typing = nil
        isShowingMore = true
    }

    // MARK: - Its picture

    /// What it is shown with when it has no photo: the drawing picked, else the one its name gets.
    var shownPicture: FoodPicture? { draft.picture ?? FoodPicture(named: draft.name) }

    var hasPickedPicture: Bool { draft.picture != nil || selectedImageData != nil }

    func onPicturePressed() {
        typing = nil
        interactor.trackEvent(event: Event.pictureStart)
        isChoosingPicture = true
    }

    /// A food has a drawing or a photo, never both.
    func onPicturePicked(_ picture: FoodPicture) {
        interactor.playHaptic(option: .selection)
        interactor.trackEvent(event: Event.pictureChosen(picture))
        dropPhoto()
        draft.picture = picture
        isChoosingPicture = false
    }

    func onPictureCleared() {
        interactor.playHaptic(option: .selection)
        dropPhoto()
        draft.picture = nil
        isChoosingPicture = false
    }

    private func dropPhoto() {
        selectedPhotoItem = nil
        selectedImageData = nil
    }

    func onImageSelectorPressed() {
        interactor.trackEvent(event: Event.imageSelectorStart)
        isImagePickerPresented = true
    }

    func onImageSelectorChanged(_ newItem: PhotosPickerItem) async {
        do {
            let data = try await newItem.loadTransferable(type: Data.self)
            // A drawing, or another photo, was picked while this one was loading.
            guard selectedPhotoItem == newItem else { return }
            if let data {
                selectedImageData = data
                draft.picture = nil
                isChoosingPicture = false
                interactor.trackEvent(event: Event.imageSelectorSuccess)
            } else {
                interactor.trackEvent(event: Event.imageSelectorCancel)
            }
        } catch {
            interactor.trackEvent(event: Event.imageSelectorFail(error: error))
        }
    }

    // MARK: - Closing it

    /// Anything entered that closing would throw away.
    var hasUnsavedChanges: Bool { !draft.isEmpty || selectedImageData != nil }

    /// Closing asks first when there is something to lose.
    func onCancelPressed() {
        guard hasUnsavedChanges else {
            router.dismissScreen()
            return
        }
        router.showConfirmationDialog(
            title: String(localized: "Discard this food?"),
            subtitle: nil,
            buttons: {
                AnyView(
                    Group {
                        Button("Discard Food", role: .destructive) {
                            self.router.dismissScreen()
                        }
                        Button("Keep Editing", role: .cancel) { }
                    }
                )
            }
        )
    }

    // MARK: - Saving it

    func onSavePressed() {
        onStopTypingPressed()
        guard !isSaving, let userId = interactor.currentUser?.userId, let food = draft.food(authorId: userId) else { return }
        isSaving = true
        interactor.trackEvent(event: Event.createFoodStart)
        Task {
            defer { isSaving = false }
            do {
                try await interactor.saveFood(food, image: selectedImageData.flatMap { PlatformImage(data: $0) })
                interactor.trackEvent(event: Event.createFoodSuccess)
                interactor.playHaptic(option: .success)
                router.dismissScreen()
                onSaved?(food)
            } catch {
                interactor.trackEvent(event: Event.createFoodFail(error: error))
                interactor.playHaptic(option: .error)
                // Saving is what closes this form. Silence leaves a filled-in form and a button
                // that appears to do nothing.
                router.showSimpleAlert(
                    title: String(localized: "Unable to Create Food"),
                    subtitle: String(localized: "Please check your internet connection and try again.")
                )
            }
        }
    }

    // MARK: - Its label and its barcode

#if !targetEnvironment(macCatalyst)
    func onBarcodeScannerPressed() {
        typing = nil
        router.showBarcodeScannerView(delegate: BarcodeScannerDelegate(onBarcodeScanned: { [weak self] barcode in
            self?.draft.barcode = barcode
        }))
    }

    /// The label fills in the figures. What was typed already for a name, a brand or a barcode stays.
    func onPhotographLabelPressed() {
        typing = nil
        router.showBarcodeScannerView(delegate: BarcodeScannerDelegate(onLabelRead: { [weak self] in self?.fillIn(from: $0) }))
    }
#endif

    private func fillIn(from label: FoodModel) {
        var read = CreateFoodDraft(label: label)
        if !draft.name.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty { read.name = draft.name }
        if !draft.brandName.isEmpty { read.brandName = draft.brandName }
        read.barcode = draft.barcode ?? read.barcode
        read.picture = draft.picture
        draft = read
        isFromLabel = true
    }
}

extension CreateFoodPresenter {
    enum Event: LoggableEvent {
        case onAppear
        case onDisappear
        case pictureStart
        case pictureChosen(FoodPicture)
        case imageSelectorStart
        case imageSelectorSuccess
        case imageSelectorCancel
        case imageSelectorFail(error: Error)
        case createFoodStart
        case createFoodSuccess
        case createFoodFail(error: Error)

        var eventName: String {
            switch self {
            case .onAppear:              "CreateFoodView_Appear"
            case .onDisappear:           "CreateFoodView_Disappear"
            case .pictureStart:          "CreateFoodView_Picture_Start"
            case .pictureChosen:         "CreateFoodView_Picture_Chosen"
            case .imageSelectorStart:    "IngredientImageSelector_Start"
            case .imageSelectorSuccess:  "IngredientImageSelector_Success"
            case .imageSelectorCancel:   "IngredientImageSelector_Cancel"
            case .imageSelectorFail:     "IngredientImageSelector_Fail"
            case .createFoodStart:       "CreateFoodView_CreateFood_Start"
            case .createFoodSuccess:     "CreateFoodView_CreateFood_Success"
            case .createFoodFail:        "CreateFoodView_CreateFood_Fail"
            }
        }

        var parameters: [String: Any]? {
            switch self {
            case .pictureChosen(let picture): ["picture": picture.rawValue]
            case .imageSelectorFail(let error), .createFoodFail(let error): error.eventParameters
            default: nil
            }
        }

        var type: LogType {
            switch self {
            case .imageSelectorFail, .createFoodFail: .severe
            default: .analytic
            }
        }
    }
}
