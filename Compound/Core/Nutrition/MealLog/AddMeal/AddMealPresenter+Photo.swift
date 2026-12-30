//
//  AddMealPresenter+Photo.swift
//  Compound
//
//  A photo of the meal, and the foods an AI sees in it: all logged in one tap, or checked one at a time with
//  the photo still there.
//

import SwiftUI

/// The foods seen in a photo, and which of them have been looked at. They are on the plate like any other.
struct PhotoCheck {
    let image: UIImage
    /// What each is on the plate by.
    var foods: [String] = []
    /// Opened, changed or swapped. The others are still only guesses.
    private(set) var checked: Set<String> = []
    private(set) var openKey: String?
    /// The amount of the one that is open.
    var edit: AmountEdit?
    var typing: KeypadEntry?

    init(image: UIImage) {
        self.image = image
    }

    mutating func open(_ item: MealItemModel, food: FoodModel?) {
        openKey = item.foodKey
        checked.insert(item.foodKey)
        edit = AmountEdit(item: item, food: food, usual: nil)
        typing = nil
    }

    mutating func close() {
        openKey = nil
        edit = nil
        typing = nil
    }

    mutating func remove(_ key: String) {
        foods.removeAll { $0 == key }
        checked.remove(key)
        if openKey == key { close() }
    }

    /// Foods the photo missed, which someone picked themselves.
    mutating func add(_ items: [MealItemModel]) {
        for key in items.map(\.foodKey) where !foods.contains(key) { foods.append(key) }
        checked.formUnion(items.map(\.foodKey))
    }

    /// Another food in its place.
    mutating func swap(_ key: String, for other: String) {
        guard other != key else { return }
        if foods.contains(other) {
            foods.removeAll { $0 == key }
        } else {
            foods = foods.map { $0 == key ? other : $0 }
        }
        checked.remove(key)
        checked.insert(other)
        if openKey == key { close() }
    }
}

extension AddMealPresenter {

    // MARK: - Photo

    /// Kept once the user has been told where a meal's photo goes.
    static let photoDisclosedKey = "meal_photo_disclosed"

    /// Straight to the camera, but for the first time, when it says where the photo goes.
    func onPhotographPressed() {
        guard !defaults.bool(forKey: Self.photoDisclosedKey) else {
            Task { await openCamera() }
            return
        }
        router.showPhotoDisclosure(
            onTake: { [weak self] in
                Task { @MainActor in
                    self?.defaults.set(true, forKey: Self.photoDisclosedKey)
                    await self?.openCamera()
                }
            },
            onChoose: { [weak self] in
                Task { @MainActor in
                    self?.defaults.set(true, forKey: Self.photoDisclosedKey)
                    self?.isPhotoLibraryShown = true
                }
            }
        )
    }

    func onChoosePhotoPressed() {
        isPhotoLibraryShown = true
    }

    private func openCamera() async {
        let access = await interactor.resolveCameraAccess(isSupported: isCameraSupported)
        if access == .authorized {
            isCameraShown = true
            return
        }
        let choose: @Sendable () -> Void = { [weak self] in
            Task { @MainActor in self?.isPhotoLibraryShown = true }
        }
        let openSettings: @Sendable () -> Void = { [weak self] in
            Task { @MainActor in self?.interactor.openAppSettings() }
        }
        router.showNoCamera(onChoose: choose, onOpenSettings: access == .denied ? openSettings : nil)
    }

    /// Another photo takes the last one's foods off the plate, and what is found in it goes on.
    func onPhotoPicked(_ image: UIImage) async {
        let last = photo?.foods ?? []
        brought = last.reduce(brought) { Tray.without($0, $1) }
        if !last.isEmpty { setItems(last.reduce(mealLog.items) { Tray.without($0, $1) }) }
        photo = PhotoCheck(image: image)
        await readPhoto()
    }

    /// The same photo again, once there is a connection.
    func onTryPhotoAgainPressed() async {
        await readPhoto()
    }

    private func readPhoto() async {
        guard let image = photo?.image else { return }
        isCheckingPhoto = true
        let found = Tray.onceEach(await photoEstimate.items(in: image))
        guard photo?.image === image else { return }
        guard !found.isEmpty else {
            keepOrForgetPhoto()
            return
        }
        photo?.foods = found.map(\.foodKey)
        bring(found)
        keepOrForgetPhoto()
        interactor.playHaptic(option: .success)
    }

    func onPhotoUnreadable() {
        router.showSimpleAlert(
            title: String(localized: "Unable to Load Photo"),
            subtitle: String(localized: "Please try again.")
        )
    }

    // MARK: - Checking it

    /// The photo's foods that are still on the plate.
    var photoItems: [MealItemModel] {
        (photo?.foods ?? []).compactMap { Tray.onPlate(mealLog.items, $0) }
    }

    var openGuess: MealItemModel? {
        photo?.openKey.flatMap { Tray.onPlate(mealLog.items, $0) }
    }

    /// How many are guesses nobody has looked at.
    var guessCount: Int {
        photoItems.filter { photo?.checked.contains($0.foodKey) == false }.count
    }

    func onPhotoPressed() {
        isCheckingPhoto = true
    }

    /// Back to the whole plate, with the photo's foods on it.
    func onPhotoDone() {
        photo?.close()
        isCheckingPhoto = false
    }

    func onGuessPressed(_ item: MealItemModel) {
        interactor.playHaptic(option: .selection)
        guard photo?.openKey != item.foodKey else {
            photo?.close()
            return
        }
        photo?.open(item, food: item.sourceType == .ingredient ? food(item.sourceId) : nil)
    }

    /// The plate follows each change. At nothing it keeps the last amount: the bin takes a food off.
    func onGuessChanged(_ change: (inout AmountEdit) -> Void) {
        guard var edit = photo?.edit else { return }
        change(&edit)
        photo?.edit = edit
        if edit.value > 0 { setItems(Tray.put(edit.item, on: mealLog.items)) }
    }

    func onGuessFigurePressed() {
        guard let edit = photo?.edit else { return }
        photo?.typing = photo?.typing == nil ? KeypadEntry(edit.shown, fractionDigits: edit.isInParts ? 2 : 1) : nil
    }

    func onGuessTyped() {
        guard let typing = photo?.typing else { return }
        photo?.typing = nil
        onGuessChanged { $0.show(typing.value) }
    }

    func onGuessRemoved() {
        guard let key = photo?.openKey else { return }
        interactor.playHaptic(option: .selection)
        photo?.remove(key)
        brought = Tray.without(brought, key)
        setItems(Tray.without(mealLog.items, key))
    }

    /// The food it should have been, at the weight the photo's was judged to have.
    func onGuessSwapPressed() {
        guard let guess = openGuess else { return }
        pick { [weak self] items in
            guard let self, let first = items.first else { return }
            let item = first.atQuantity(of: openGuess ?? guess)
            let key = guess.foodKey
            photo?.swap(key, for: item.foodKey)
            brought = Tray.without(brought, key)
            setItems(Tray.without(mealLog.items, key))
            bring([item] + items.dropFirst())
            photo?.add(Array(items.dropFirst()))
        }
    }

    /// A food the photo didn't show.
    func onGuessMissingPressed() {
        pick { [weak self] items in
            self?.bring(items)
            self?.photo?.add(items)
        }
    }

    private func pick(_ onPicked: @escaping ([MealItemModel]) -> Void) {
        router.showAddMealView(delegate: AddMealDelegate(
            mealLog: MealLogModel(authorId: mealLog.authorId, dayKey: mealLog.dayKey, date: mealLog.date, items: []),
            opensOn: .search,
            onPicked: onPicked
        ))
    }

    /// The day after all of the plate, or up to the figure still being set.
    var dayLeft: DayLeft {
        // Silent: a local read; empty is the fallback.
        let meals = ((try? interactor.getMeals(for: mealLog.dayKey)) ?? []).filter { $0.mealId != mealLog.mealId }
        return DayLeft(
            moment: Calendar.current.isDateInToday(mealLog.date) ? .afterThis : .day(mealLog.date),
            before: DayLeft.Amounts(meals),
            adding: DayLeft.Amounts([mealLog]),
            target: dailyTarget
        )
    }
}

extension MealItemModel {
    /// This food at as much as there was of another, when both have a weight or both a volume. A swap keeps
    /// how much was on the plate.
    func atQuantity(of other: MealItemModel) -> MealItemModel {
        let pairs = [(resolvedGrams, other.resolvedGrams), (resolvedMilliliters, other.resolvedMilliliters)]
        for case (let own?, let wanted?) in pairs where own > 0 && wanted > 0 {
            return with(amount: NutritionScaling.rounded(amount * wanted / own, places: 2))
        }
        return self
    }
}
