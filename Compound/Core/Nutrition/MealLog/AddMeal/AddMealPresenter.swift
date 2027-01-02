//
//  AddMealPresenter.swift
//  Compound
//
//  Created by Andrew Coyle on 26/10/2025.
//

import SwiftUI

/// Fills a plate and logs it. What is on it is kept on the device until then, so closing the app halfway
/// loses nothing.
@Observable
@MainActor
class AddMealPresenter {
    let interactor: AddMealInteractor
    let router: AddMealRouter

    let search: FoodSearch
    /// What the AI made of the photo, and of the words typed.
    let photoEstimate: MealEstimates
    let wordsEstimate: MealEstimates

    /// The meal as it is being built. Each food is on it once.
    private(set) var mealLog: MealLogModel
    /// Foods that came from elsewhere than a tile: each has one of its own from then on, even once it is
    /// off the plate.
    var brought: [MealItemModel]
    /// The foods of the usual meals picked.
    private(set) var mealFoods: [MealItemModel] = []
    /// The foods of the usual meal picked last, which go on one just after another.
    private(set) var dealt: [String] = []
    private(set) var offers = Offers()
    /// The food whose amount is being changed in the foot.
    private(set) var editing: AmountEdit?

    // MARK: Camera

    /// Which camera the foot holds.
    enum Camera { case barcode, meal }

    private(set) var camera: Camera?
    /// Whether the meal's camera can be used, and if not, why not.
    private(set) var cameraAccess: CameraAccess = .notDetermined
    /// The scanner is on a label, which has its own main button.
    private(set) var isReadingLabel = false
    /// The amount being changed is of a food just scanned, so there may be another to scan.
    private(set) var isAmountOfScan = false

    // MARK: Estimate

    var isPhotoLibraryShown = false
    /// The foods an AI made out, as they are checked. They are on the plate only once they are added.
    var check: EstimateCheck?
    /// Whether they are what the screen shows.
    var isChecking = false
    /// Its note has the keyboard.
    var isWritingNote = false
    /// The foods that were added from one, which show as added even where a usual tile could be theirs.
    var estimated: Set<String> = []
    let keptPhotos: KeptMealPhotos
    /// It waits on this phone for a signal.
    var isPhotoKept = false

    // MARK: Sheets

    var isShowingNutrients = false
    var nutritionScope: NutritionScope = .plate
    /// Presents the time picker behind the toolbar's time.
    var isEditingMealTime = false

    /// Goes up each time the search field should take the keyboard.
    private(set) var searchRequests = 0
    /// Goes up each time it should let go of it, so that the plate shows what was just put on it.
    var searchEnds = 0

    /// How long the cover gets to finish arriving before anything opens over it. A sheet
    /// presented while the cover is still animating in is dropped by the system and reported as
    /// dismissed; SwiftfulRouting waits the same 0.55 s between back-to-back presentations.
    /// Injectable so a test need not wait it out.
    private let arrivalDelay: Duration
    private var opensOn: AddMealStart?
    private let onLogged: ((String) -> Void)?
    private let onPicked: (([MealItemModel]) -> Void)?
    private let onGone: (() -> Void)?
    let isCameraSupported: Bool
    let defaults: UserDefaults

    init(
        interactor: AddMealInteractor,
        router: AddMealRouter,
        delegate: AddMealDelegate,
        arrivalDelay: Duration = .milliseconds(550),
        searchDebounce: Duration = .milliseconds(700),
        isCameraSupported: Bool = UIImagePickerController.isSourceTypeAvailable(.camera),
        defaults: UserDefaults = .standard,
        keptPhotos: KeptMealPhotos? = nil
    ) {
        self.interactor = interactor
        self.router = router
        self.search = FoodSearch(interactor: interactor, searchDebounce: searchDebounce)
        self.photoEstimate = MealEstimates(interactor: interactor)
        self.wordsEstimate = MealEstimates(interactor: interactor)
        var meal = delegate.mealLog
        meal.items = Tray.onceEach(meal.items)
        self.mealLog = meal
        self.brought = meal.items
        self.opensOn = delegate.opensOn
        self.onLogged = delegate.onLogged
        self.onPicked = delegate.onPicked
        self.arrivalDelay = arrivalDelay
        self.isCameraSupported = isCameraSupported
        self.defaults = defaults
        self.onGone = delegate.onGone
        self.keptPhotos = keptPhotos ?? KeptMealPhotos(userId: delegate.mealLog.authorId)
        refreshOffers()
    }

    func onViewAppear() {
        interactor.trackEvent(event: Event.onAppear)
        guard let start = opensOn else { return }
        opensOn = nil
        if start == .barcode {
            // In the foot already as the logger arrives: nothing opens over it.
            #if !targetEnvironment(macCatalyst)
            onBarcodePressed()
            #endif
            return
        }
        Task {
            try? await Task.sleep(for: arrivalDelay)
            switch start {
            case .barcode: break
            case .photo: onPhotographPressed()
            case .search: searchRequests += 1
            case .kept(let photo): await onKeptPhotoOpened(photo)
            }
        }
    }

    func onViewDisappear() {
        search.cancel()
        onGone?()
        interactor.trackEvent(event: Event.onDisappear)
    }

    /// Whether its foods go somewhere else in place of being logged here.
    var isPicking: Bool { onPicked != nil }
    var settings: FoodLogSettings { interactor.foodLogSettings }
    var mealName: MealName { MealName(at: mealLog.date) }

    // MARK: - What there is to pick

    /// A food or recipe, at the amount it was last logged at.
    struct Offer: Identifiable {
        let pick: RecentPick
        let item: MealItemModel
        var id: String { item.foodKey }
    }

    struct Offers {
        var usualMeals: [Tray.UsualMeal] = []
        var usual: [Offer] = []
        var lately: [Offer] = []
        var recent: [Offer] = []
    }

    /// Changes when what is offered may have: another meal of the day, or something still arriving.
    var offersKey: String {
        [
            mealName.rawValue, mealLog.dayKey, "\(interactor.userMeals.count)", "\(interactor.foods.count)",
            "\(interactor.userRecipeTemplates.count)"
        ].joined(separator: " ")
    }

    /// Worked out when it may have changed, not each time it is drawn: it reads every meal logged.
    func refreshOffers() {
        let meals = interactor.userMeals
        let picks = interactor.foods.map(RecentPick.food) + interactor.userRecipeTemplates.map(RecentPick.recipe)
        let byKey = Dictionary(picks.map { ($0.foodKey, $0) }, uniquingKeysWith: { first, _ in first })
        let offer = { (pick: RecentPick) in Offer(pick: pick, item: pick.item(lastLoggedIn: meals)) }
        let usual = Tray.usualFoods(meals, name: mealName, before: mealLog.date)
            .compactMap { byKey[$0] }
            .prefix(Tray.mostUsualFoods)
        let isUsual = Set(usual.map(\.foodKey))
        let recent = meals.recentPicks(foods: interactor.foods, recipes: interactor.userRecipeTemplates).map(offer)
        offers = Offers(
            usualMeals: Tray.usualMeals(meals, name: mealName, before: mealLog.date),
            usual: usual.map(offer),
            lately: Array(recent.filter { !isUsual.contains($0.id) }.prefix(Tray.mostLately)),
            recent: recent
        )
    }

    /// Foods on the plate, or that were, with no tile among the usual or the late ones.
    /// An estimate's are always here, so that what it added can be seen.
    var broughtTiles: [MealItemModel] { brought.filter { !isOffered($0) || estimated.contains($0.foodKey) } }

    /// The usual foods, then those of the usual meals picked: below, so nothing moves under the finger that
    /// picked the meal.
    var usualTiles: [MealItemModel] {
        offeredTiles(offers.usual) + mealFoods.filter { !isOffered($0) && Tray.onPlate(brought, $0.foodKey) == nil }
    }

    var latelyTiles: [MealItemModel] { offeredTiles(offers.lately) }

    private func offeredTiles(_ offers: [Offer]) -> [MealItemModel] {
        offers.map(\.item).filter { !estimated.contains($0.foodKey) }
    }

    /// Nothing has been logged yet to offer again.
    var isNew: Bool {
        offers.usualMeals.isEmpty && usualTiles.isEmpty && offers.lately.isEmpty && broughtTiles.isEmpty && check == nil
    }

    private func isOffered(_ item: MealItemModel) -> Bool {
        (offers.usual + offers.lately).contains { $0.id == item.foodKey }
    }

    /// A food as it is on the plate, if it is.
    func onPlate(_ item: MealItemModel) -> MealItemModel? {
        Tray.onPlate(mealLog.items, item.foodKey)
    }

    // MARK: - Filling the plate

    /// On the plate, or off it again.
    func onTilePressed(_ item: MealItemModel) {
        interactor.playHaptic(option: .selection)
        if onPlate(item) != nil {
            setItems(Tray.without(mealLog.items, item.foodKey))
        } else {
            setItems(mealLog.items + [item.asNewItem()])
        }
    }

    func onUsualMealPressed(_ meal: Tray.UsualMeal) {
        interactor.playHaptic(option: .selection)
        mealFoods = meal.items.reduce(mealFoods) { Tray.put($1, on: $0) }
        setItems(Tray.taking(meal, on: mealLog.items, others: offers.usualMeals))
        dealt = meal.items.map(\.foodKey)
    }

    func isTaken(_ meal: Tray.UsualMeal) -> Bool {
        Tray.isTaken(meal, on: mealLog.items)
    }

    /// Down to nothing takes it off the plate.
    func onNudged(_ item: MealItemModel, isUp: Bool) {
        guard let item = onPlate(item) else { return }
        interactor.playHaptic(option: .selection)
        let amount = Tray.nudged(item.amount, unit: item.unit, isUp: isUp)
        setItems(amount > 0 ? Tray.put(item.with(amount: amount), on: mealLog.items) : Tray.without(mealLog.items, item.foodKey))
    }

    /// Puts foods on the plate that no tile may be of.
    func bring(_ items: [MealItemModel]) {
        guard !items.isEmpty else { return }
        brought = items.reduce(brought) { Tray.put($1, on: $0) }
        setItems(items.reduce(mealLog.items) { Tray.put($1, on: $0) })
    }

    func setItems(_ items: [MealItemModel]) {
        // An estimate can still come in while the logger closes: it would be a draft of a meal that is logged.
        guard !isLogged else { return }
        dealt = []
        mealLog.items = items
        saveDraft()
    }

    // MARK: - Changing an amount

    func onAmountPressed(_ item: MealItemModel) {
        guard let item = onPlate(item) else { return }
        let food = item.sourceType == .ingredient ? self.food(item.sourceId) : nil
        let pick = food.map(RecentPick.food) ?? recipe(of: item).map(RecentPick.recipe)
        closeCamera()
        isAmountOfScan = false
        editing = AmountEdit(item: item, food: food, usual: pick?.item(lastLoggedIn: interactor.userMeals))
    }

    /// The plate follows each change, so that the figures under it do too. At nothing it waits for Done.
    func onAmountChanged(_ change: (inout AmountEdit) -> Void) {
        guard var edit = editing else { return }
        change(&edit)
        editing = edit
        if edit.value > 0 { setItems(Tray.put(edit.item, on: mealLog.items)) }
    }

    func onAmountDone() {
        if let editing, editing.value <= 0 { setItems(Tray.without(mealLog.items, editing.key)) }
        if let editing { FoodUnits.remember(editing) }
        editing = nil
    }

    func onAmountRemoved() {
        guard let key = editing?.key else { return }
        setItems(Tray.without(mealLog.items, key))
        editing = nil
    }

    /// Foods from Open Food Facts that were picked, until the library has them.
    private var external: [String: FoodModel] = [:]

    func food(_ id: String) -> FoodModel? {
        interactor.foods.first { $0.ingredientId == id } ?? external[id]
    }

    /// The drawing picked for a food of the user's own.
    func picture(of item: MealItemModel) -> FoodPicture? {
        item.sourceType == .ingredient ? food(item.sourceId)?.chosenPicture : nil
    }

    /// A recipe's picture. One that was deleted since has only its name to go by.
    func recipePicture(of item: MealItemModel) -> RecipePicture? {
        recipe(of: item)?.shownPicture
    }

    private func recipe(of item: MealItemModel) -> RecipeTemplateModel? {
        guard item.sourceType == .recipe else { return nil }
        return interactor.userRecipeTemplates.first { $0.recipeId == item.sourceId }
    }

    // MARK: - Searching

    func onSearchTextChanged() {
        wordsEstimate.startOver()
        search.onTextChanged()
    }

    /// A match at the amount it was last logged at, for its row and its tap.
    func item(of pick: RecentPick) -> MealItemModel {
        offers.recent.first { $0.id == pick.foodKey }?.item ?? pick.item(lastLoggedIn: interactor.userMeals)
    }

    /// On the plate, or off it. The field empties for the next one.
    func onResultPressed(_ pick: RecentPick) {
        interactor.playHaptic(option: .selection)
        let item = item(of: pick)
        if onPlate(item) != nil {
            setItems(Tray.without(mealLog.items, item.foodKey))
        } else {
            keep(pick)
            bring([item])
        }
        search.text = ""
    }

    /// A food from Open Food Facts goes into the user's library, so that what is logged points at a food of
    /// theirs.
    private func keep(_ pick: RecentPick) {
        guard case .food(let food) = pick, food.authorId == nil else { return }
        external[food.ingredientId] = food
        Task { await interactor.saveExternalFood(food) }
    }

    // MARK: - The less usual ways

    func onPickerPressed(_ mode: NutritionPickerMode) {
        router.showNutritionLibraryPickerView(delegate: NutritionLibraryPickerDelegate(
            opensOn: mode,
            plate: { [weak self] in self?.mealLog.items ?? [] },
            plateDate: mealLog.date,
            onPick: { [weak self] in self?.bring([$0]) },
            onTakeOff: { [weak self] in self?.takeOff($0) },
            onLog: { [weak self] in self?.logFromPicker() },
            onDidDismiss: { [weak self] in self?.onPickerGone() }
        ))
    }

    private func takeOff(_ item: MealItemModel) {
        setItems(Tray.without(mealLog.items, item.foodKey))
    }

    private func onPickerGone() {
        if closeOnceThePickerHasGone {
            router.dismissScreen()
        } else if logsOnceThePickerHasGone {
            logsOnceThePickerHasGone = false
            onLogPressed()
        }
    }

    // MARK: - The cameras

    /// Opens the scanner in the foot, or closes it again.
    func onBarcodePressed() {
        interactor.playHaptic(option: .selection)
        open(camera == .barcode ? nil : .barcode)
    }

    /// With Quick Add on nothing is asked after a scan, so the camera stays for the next one.
    var scannerDelegate: BarcodeScannerDelegate {
        BarcodeScannerDelegate(
            onFoodFound: { [weak self] in self?.onFoodScanned($0) },
            onJustCalories: { [weak self] in
                self?.closeCamera()
                self?.onPickerPressed(.quickAdd)
            },
            onReadsLabel: { [weak self] in self?.isReadingLabel = $0 },
            onClose: { [weak self] in self?.closeCamera() },
            staysOpen: settings.quickAddEnabled
        )
    }

    private func onFoodScanned(_ food: FoodModel) {
        keep(.food(food))
        let item = food.quickAddItem(lastLoggedIn: interactor.userMeals)
        // Scanned again, it keeps the amount it has.
        if onPlate(item) == nil { bring([item]) }
        guard !settings.quickAddEnabled else { return }
        onAmountPressed(item)
        isAmountOfScan = editing != nil
    }

    /// Keeps the amount as it stands, and goes back to the camera.
    func onScanAnotherPressed() {
        onAmountDone()
        open(.barcode)
    }

    func onCameraClosed() {
        closeCamera()
    }

    /// In words instead, in the search field.
    func onDescribePressed() {
        closeCamera()
        isChecking = false
        searchRequests += 1
    }

    func onOpenSettingsPressed() {
        interactor.openAppSettings()
    }

    func onCameraFailed(_ error: Error) {
        interactor.trackEvent(event: Event.cameraFail(error: error))
        router.showSimpleAlert(title: String(localized: "Camera Unavailable"), subtitle: String(localized: "Please try again."))
    }

    /// The meal's camera, or why it can't be used.
    func openMealCamera() async {
        open(.meal)
        cameraAccess = await interactor.resolveCameraAccess(isSupported: isCameraSupported)
    }

    func closeCamera() {
        open(nil)
    }

    private func open(_ camera: Camera?) {
        if camera != nil {
            // Opened again, it starts from the permission as it is then.
            cameraAccess = .notDetermined
            editing = nil
        }
        isReadingLabel = false
        self.camera = camera
    }

    // MARK: - Logging

    /// Set while the meal is being logged, so a second tap cannot log it twice.
    private(set) var isSaving = false
    private var isLogged = false
    /// Set when the picker's Log has saved the meal and closed the picker, so the logger closes
    /// once the picker has gone.
    private var closeOnceThePickerHasGone = false

    /// Set when the picker's Log was pressed with an estimate not added yet, which has to be asked about here.
    private var logsOnceThePickerHasGone = false

    /// From the check it logs its foods too. From the plate, where they can't be seen, it asks.
    func onLogPressed() {
        if isChecking, camera == nil {
            addGuesses()
        } else if let count = pendingCount {
            router.showGuessesNotAdded(
                count: count,
                onAdd: { [weak self] in
                    Task { @MainActor in
                        self?.addGuesses()
                        self?.logPlate()
                    }
                },
                onWithout: { [weak self] in
                    Task { @MainActor in self?.logPlate() }
                }
            )
            return
        }
        logPlate()
    }

    private func logPlate() {
        saveMeal { [weak self] in self?.router.dismissScreen() }
    }

    /// The picker's Log, and the amount screen's. iOS will not dismiss this cover in the same
    /// update as the sheet over it: dismissing both at once closed only the top screen and left a
    /// logged meal on screen. So the picker goes first and `onPickerGone` takes the logger after it.
    private func logFromPicker() {
        guard pendingCount == nil else {
            logsOnceThePickerHasGone = true
            router.dismissLastEnvironment()
            return
        }
        saveMeal { [weak self] in
            self?.closeOnceThePickerHasGone = true
            self?.router.dismissLastEnvironment()
        }
    }

    private func saveMeal(thenDismiss dismiss: @escaping () -> Void) {
        guard !isSaving, !isLogged, !mealLog.items.isEmpty else { return }
        if let onPicked {
            isLogged = true
            onPicked(mealLog.items)
            dismiss()
            return
        }
        isSaving = true
        Task {
            defer { isSaving = false }
            interactor.trackEvent(event: Event.saveMealStart)
            do {
                let meal = mealLog
                // Before it is saved: from then on its foods have been logged.
                let newFoods = meal.items.newFoods(library: interactor.foods, loggedIn: interactor.userMeals)
                try await interactor.saveMeal(meal)
                isLogged = true
                Task { [interactor] in
                    for food in newFoods { await interactor.saveExternalFood(food) }
                }
                forgetKeptPhoto()
                // The meal is saved at this point. A draft that will not delete must not report
                // the save as failed: the screen stayed open and a second Log saved it twice.
                try? interactor.deleteDraftMeal()
                interactor.trackEvent(event: Event.saveMealSuccess)
                interactor.celebrate(.mealLogged)
                onLogged?(meal.mealId)
                dismiss()
            } catch {
                interactor.trackEvent(event: Event.saveMealFail(error: error))
                interactor.playHaptic(option: .error)
                // Saving is what dismisses this screen. Without this the meal is simply still
                // sitting there, unlogged, with nothing to say the save was even attempted.
                router.showSimpleAlert(
                    title: String(localized: "Unable to Save Meal"),
                    subtitle: String(localized: "Please check your internet connection and try again.")
                )
            }
        }
    }

    /// The draft is either a meal worth coming back to or gone.
    private func saveDraft() {
        guard !isPicking else { return }
        guard !mealLog.items.isEmpty else {
            deleteDraft()
            return
        }
        do {
            try interactor.updateDraftMeal(mealLog)
        } catch {
            interactor.trackEvent(event: Event.saveDraftFail(error: error))
            router.showSimpleAlert(title: String(localized: "Unable to Save Progress"), subtitle: String(localized: "We were unable to save your meal. Please try again."))
        }
    }

    private func deleteDraft() {
        do {
            try interactor.deleteDraftMeal()
        } catch {
            interactor.trackEvent(event: Event.deleteDraftFail(error: error))
        }
    }

    /// What is on the plate is kept for next time, but an estimate not added to it would be gone.
    func onClosePressed() {
        guard !isPicking, let count = pendingCount else {
            close()
            return
        }
        router.showGuessesLeftBehind(
            count: count,
            onAdd: { [weak self] in
                Task { @MainActor in
                    self?.addGuesses()
                    self?.close()
                }
            },
            onWithout: { [weak self] in
                Task { @MainActor in self?.close() }
            }
        )
    }

    private func close() {
        keepNote()
        if mealLog.items.isEmpty, !isPicking { deleteDraft() }
        router.dismissScreen()
    }

    // MARK: - When it was eaten

    func onEditMealTimePressed() {
        isEditingMealTime = true
    }

    /// `MealLogModel.date` and `dayKey` are both `let`, so moving a meal means rebuilding it. The
    /// items come across untouched — this changes when the meal was eaten, not what was in it.
    func updateMealTime(_ newDate: Date) {
        mealLog = MealLogModel(
            mealId: mealLog.mealId,
            authorId: mealLog.authorId,
            dayKey: newDate.dayKey,
            date: newDate,
            items: mealLog.items,
            notes: mealLog.notes
        )
        if !mealLog.items.isEmpty { saveDraft() }
        if isPhotoKept { keepPhoto() }
    }
}
