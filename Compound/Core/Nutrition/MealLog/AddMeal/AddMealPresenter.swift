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
    private(set) var brought: [MealItemModel]
    /// The foods of the usual meals picked.
    private(set) var mealFoods: [MealItemModel] = []
    /// The foods of the usual meal picked last, which go on one just after another.
    private(set) var dealt: [String] = []
    private(set) var offers = Offers()
    /// The food whose amount is being changed in the foot.
    private(set) var editing: AmountEdit?

    // MARK: Photo

    var isCameraShown = false
    var isPhotoLibraryShown = false
    private(set) var photo: UIImage?
    /// What the photo's foods are on the plate by, to take them off again for another photo.
    private var seenInPhoto: [String] = []

    // MARK: Sheets

    var isShowingNutrients = false
    var nutritionScope: NutritionScope = .plate
    /// Presents the time picker behind the toolbar's time.
    var isEditingMealTime = false
    /// The time before the picker opened, so Cancel can put it back. The picker applies each
    /// change as it is made.
    private var mealTimeBeforeEditing: Date?

    /// Goes up each time the search field should take the keyboard.
    private(set) var searchRequests = 0

    /// How long the cover gets to finish arriving before anything opens over it. A sheet
    /// presented while the cover is still animating in is dropped by the system and reported as
    /// dismissed; SwiftfulRouting waits the same 0.55 s between back-to-back presentations.
    /// Injectable so a test need not wait it out.
    private let arrivalDelay: Duration
    private var opensOn: AddMealStart?
    private let onLogged: ((String) -> Void)?
    private let onPicked: (([MealItemModel]) -> Void)?
    private let isCameraSupported: Bool
    private let defaults: UserDefaults

    init(
        interactor: AddMealInteractor,
        router: AddMealRouter,
        delegate: AddMealDelegate,
        arrivalDelay: Duration = .milliseconds(550),
        searchDebounce: Duration = .milliseconds(700),
        isCameraSupported: Bool = UIImagePickerController.isSourceTypeAvailable(.camera),
        defaults: UserDefaults = .standard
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
        refreshOffers()
    }

    func onViewAppear() {
        interactor.trackEvent(event: Event.onAppear)
        guard let start = opensOn else { return }
        opensOn = nil
        Task {
            try? await Task.sleep(for: arrivalDelay)
            switch start {
            case .barcode:
                #if !targetEnvironment(macCatalyst)
                onPickerPressed(.barcode)
                #endif
            case .photo: onPhotographPressed()
            case .search: searchRequests += 1
            }
        }
    }

    func onViewDisappear() {
        search.cancel()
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
    var broughtTiles: [MealItemModel] { brought.filter { !isOffered($0) } }

    /// The usual foods, then those of the usual meals picked: below, so nothing moves under the finger that
    /// picked the meal.
    var usualTiles: [MealItemModel] {
        offers.usual.map(\.item) + mealFoods.filter { !isOffered($0) && Tray.onPlate(brought, $0.foodKey) == nil }
    }

    var latelyTiles: [MealItemModel] { offers.lately.map(\.item) }

    /// Nothing has been logged yet to offer again.
    var isNew: Bool {
        offers.usualMeals.isEmpty && usualTiles.isEmpty && offers.lately.isEmpty && broughtTiles.isEmpty && photo == nil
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
    private func bring(_ items: [MealItemModel]) {
        guard !items.isEmpty else { return }
        brought = items.reduce(brought) { Tray.put($1, on: $0) }
        setItems(items.reduce(mealLog.items) { Tray.put($1, on: $0) })
    }

    private func setItems(_ items: [MealItemModel]) {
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
        let recipe = item.sourceType == .recipe
            ? interactor.userRecipeTemplates.first { $0.recipeId == item.sourceId }
            : nil
        let pick = food.map(RecentPick.food) ?? recipe.map(RecentPick.recipe)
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
        editing = nil
    }

    func onAmountRemoved() {
        guard let key = editing?.key else { return }
        setItems(Tray.without(mealLog.items, key))
        editing = nil
    }

    /// Foods from Open Food Facts that were picked, until the library has them.
    private var external: [String: FoodModel] = [:]

    private func food(_ id: String) -> FoodModel? {
        interactor.foods.first { $0.ingredientId == id } ?? external[id]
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

    func onEstimateWordsPressed() async {
        let found = await wordsEstimate.items(describedAs: search.text)
        guard !found.isEmpty else { return }
        bring(found)
        search.text = ""
    }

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
        brought = seenInPhoto.reduce(brought) { Tray.without($0, $1) }
        if !seenInPhoto.isEmpty {
            setItems(seenInPhoto.reduce(mealLog.items) { Tray.without($0, $1) })
        }
        seenInPhoto = []
        photo = image
        let found = Tray.onceEach(await photoEstimate.items(in: image))
        guard !found.isEmpty else { return }
        seenInPhoto = found.map(\.foodKey)
        bring(found)
        interactor.playHaptic(option: .success)
    }

    func onPhotoUnreadable() {
        router.showSimpleAlert(
            title: String(localized: "Unable to Load Photo"),
            subtitle: String(localized: "Please try again.")
        )
    }

    // MARK: - The less usual ways

    /// A food found by its barcode, whose amount is changed once the scanner has gone.
    private var editsNext: MealItemModel?

    func onPickerPressed(_ mode: NutritionPickerMode) {
        router.showNutritionLibraryPickerView(delegate: NutritionLibraryPickerDelegate(
            opensOn: mode,
            plate: { [weak self] in self?.mealLog.items ?? [] },
            plateDate: mealLog.date,
            onPick: { [weak self] in self?.bring([$0]) },
            onFoodScanned: { [weak self] in self?.onFoodScanned($0) },
            onLog: { [weak self] in self?.logFromPicker() },
            onDidDismiss: { [weak self] in self?.onPickerGone() }
        ))
    }

    private func onFoodScanned(_ food: FoodModel) {
        keep(.food(food))
        let item = food.quickAddItem(lastLoggedIn: interactor.userMeals)
        // Scanned again, it keeps the amount it has.
        if onPlate(item) == nil { bring([item]) }
        if !settings.quickAddEnabled { editsNext = item }
    }

    private func onPickerGone() {
        if closeOnceThePickerHasGone {
            router.dismissScreen()
        } else if let editsNext {
            onAmountPressed(editsNext)
        }
        editsNext = nil
    }

    // MARK: - Logging

    /// Set while the meal is being logged, so a second tap cannot log it twice.
    private(set) var isSaving = false
    private var isLogged = false
    /// Set when the picker's Log has saved the meal and closed the picker, so the logger closes
    /// once the picker has gone.
    private var closeOnceThePickerHasGone = false

    func onLogPressed() {
        saveMeal { [weak self] in self?.router.dismissScreen() }
    }

    /// The picker's Log, and the amount screen's. iOS will not dismiss this cover in the same
    /// update as the sheet over it: dismissing both at once closed only the top screen and left a
    /// logged meal on screen. So the picker goes first and `onPickerGone` takes the logger after it.
    private func logFromPicker() {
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
                try await interactor.saveMeal(meal)
                isLogged = true
                // The meal is saved at this point. A draft that will not delete must not report
                // the save as failed: the screen stayed open and a second Log saved it twice.
                try? interactor.deleteDraftMeal()
                interactor.trackEvent(event: Event.saveMealSuccess)
                interactor.playHaptic(option: .success)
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

    func onClosePressed() {
        if mealLog.items.isEmpty, !isPicking { deleteDraft() }
        router.dismissScreen()
    }

    // MARK: - When it was eaten

    func onEditMealTimePressed() {
        mealTimeBeforeEditing = mealLog.date
        isEditingMealTime = true
    }

    func onMealTimeCancelled() {
        if let mealTimeBeforeEditing, mealTimeBeforeEditing != mealLog.date {
            updateMealTime(mealTimeBeforeEditing)
        }
        isEditingMealTime = false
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
    }
}
