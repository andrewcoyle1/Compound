//
//  FoodsPresenter.swift
//  Compound
//
//  Created by Andrew Coyle on 26/10/2025.
//

import SwiftUI

/// The foods in the user's own library.
@Observable
@MainActor
class FoodsPresenter {
    private let interactor: FoodsInteractor
    private let router: FoodsRouter

    enum Filter: CaseIterable {
        case all
        case favourites
        case mostEaten

        var title: String {
            switch self {
            case .all: String(localized: "All")
            case .favourites: String(localized: "Favorites")
            case .mostEaten: String(localized: "Most Eaten")
            }
        }
    }

    /// A food at the amount its + logs.
    struct Entry: Identifiable {
        let food: FoodModel
        let item: MealItemModel
        let isFavourite: Bool
        /// It was saved without its calories, and is the user's to fill in.
        var asksForCalories = false
        /// Only its author can change a food.
        var isOwn = false

        var id: String { food.id }
    }

    var filter: Filter = .all
    var searchText = ""
    private(set) var isLogging = false
    /// The figures of a food that was saved without them, while they are filled in.
    private(set) var figures: FoodFigures?
    private(set) var labelNote: String?
    private(set) var isSaving = false
    var isAddingFigures = false
    /// The sheet makes room for the camera, and comes back after it.
    private var isReadingLabel = false
    /// What the camera in the foot is reading, while it is open.
    private(set) var scan: BarcodeScannerDelegate?
    private var logged = LoggedBefore()

    init(
        interactor: FoodsInteractor,
        router: FoodsRouter
    ) {
        self.interactor = interactor
        self.router = router
        refreshLogged()
    }

    func onViewAppear() {
        interactor.trackScreenEvent(event: Event.onAppear)
    }

    func onViewDisappear() {
        interactor.trackEvent(event: Event.onDisappear)
    }

    // MARK: - What it lists

    /// Changes when what was logged may have.
    var mealCount: Int { interactor.userMeals.reduce(0) { $0 + $1.items.count + 1 } }

    func refreshLogged() {
        logged = LoggedBefore(meals: interactor.userMeals)
    }

    var isEmpty: Bool { interactor.foods.isEmpty }

    /// Foods with a brand stay out when the settings leave them out.
    private var library: [FoodModel] {
        let settings = interactor.foodLogSettings
        return interactor.foods.filter { settings.showBrandedFoods || $0.brandName == nil }
    }

    var entries: [Entry] {
        let favourites = Set(interactor.foodLogSettings.favouriteFoodIds)
        let query = searchText.trimmingCharacters(in: .whitespacesAndNewlines)
        let found = library.filter { food in
            query.isEmpty || [food.name, food.brandName, food.description].contains { $0?.localizedStandardContains(query) == true }
        }
        let shown: [FoodModel]
        switch filter {
        case .all:
            shown = found.sorted(by: Self.byName)
        case .favourites:
            shown = found.filter { favourites.contains($0.id) }.sorted(by: Self.byName)
        case .mostEaten:
            shown = found.filter { times($0) > 0 }.sorted {
                times($0) == times($1) ? Self.byName($0, $1) : times($0) > times($1)
            }
        }
        let userId = interactor.currentUser?.userId
        return shown.map { food in
            Entry(
                food: food,
                item: logged.item(of: .food(food)),
                isFavourite: favourites.contains(food.id),
                asksForCalories: food.calories == nil && FoodFigures(food: food, userId: userId) != nil,
                isOwn: userId != nil && food.authorId == userId
            )
        }
    }

    private func times(_ food: FoodModel) -> Int { logged.times[RecentPick.food(food).foodKey] ?? 0 }

    private static func byName(_ one: FoodModel, _ other: FoodModel) -> Bool {
        one.name.localizedStandardCompare(other.name) == .orderedAscending
    }

    // MARK: - What a tap does

    func onFilterChanged() {
        interactor.trackEvent(event: Event.filterChanged(filter))
    }

    func onFoodPressed(_ food: FoodModel) {
        scan = nil
        router.showFoodAmountView(delegate: FoodAmountDelegate(pick: .food(food)))
    }

    /// A food with no calories has nothing to show for an amount, so it asks for them first.
    func onEntryPressed(_ entry: Entry) {
        guard entry.asksForCalories else { return onFoodPressed(entry.food) }
        scan = nil
        figures = FoodFigures(food: entry.food, userId: interactor.currentUser?.userId)
        labelNote = nil
        figures?.open(.calories)
        isAddingFigures = figures != nil
        interactor.trackEvent(event: Event.figuresOpened)
    }

    func onLogPressed(_ entry: Entry) {
        guard !isLogging else { return }
        isLogging = true
        interactor.trackEvent(event: Event.logStart)
        Task {
            defer { isLogging = false }
            do {
                try await interactor.logNow(entry.item.asNewItem())
                interactor.trackEvent(event: Event.logSuccess)
            } catch {
                interactor.trackEvent(event: Event.logFail(error: error))
                interactor.playHaptic(option: .error)
                router.showFailure(String(localized: "Unable to Log Food"), error: error)
            }
        }
    }

    // MARK: - What a long press offers

    func actions(for entry: Entry) -> FoodLibraryPlate.Actions {
        FoodLibraryPlate.Actions(
            onEdit: entry.isOwn ? { self.onEditPressed(entry.food) } : nil,
            onFavourite: { self.onFavouritePressed(entry) },
            onDelete: entry.isOwn ? { self.onDeletePressed(entry.food) } : nil
        )
    }

    func onEditPressed(_ food: FoodModel) {
        scan = nil
        router.showCreateFoodView(delegate: CreateFoodDelegate(editing: food))
    }

    func onFavouritePressed(_ entry: Entry) {
        interactor.playHaptic(option: .selection)
        interactor.trackEvent(event: Event.favouriteStart)
        Task {
            do {
                try await interactor.setFavouriteFood(id: entry.food.id, isFavourite: !entry.isFavourite)
                interactor.trackEvent(event: Event.favouriteSuccess)
            } catch {
                interactor.trackEvent(event: Event.favouriteFail(error: error))
                router.showFailure(String(localized: "Unable to Update Favorites"), error: error)
            }
        }
    }

    func onDeletePressed(_ food: FoodModel) {
        router.showAlert(
            title: String(localized: "Delete Food"),
            subtitle: String(localized: "Are you sure you want to delete '\(food.name)'? This action cannot be undone."),
            buttons: {
                AnyView(HStack {
                    Button("Delete", role: .destructive) { Task { await self.delete(food) } }
                    Button("Cancel", role: .cancel) { }
                })
            }
        )
    }

    func delete(_ food: FoodModel) async {
        interactor.trackEvent(event: Event.deleteStart)
        do {
            try await interactor.deleteFood(ingredientId: food.id)
            interactor.playHaptic(option: .success)
            interactor.trackEvent(event: Event.deleteSuccess)
        } catch {
            interactor.playHaptic(option: .error)
            interactor.trackEvent(event: Event.deleteFail(error: error))
            router.showSimpleAlert(title: String(localized: "Failed to delete food"), subtitle: String(localized: "Please try again later"))
        }
    }

    // MARK: - Figures it was saved without

    func onFigurePressed(_ key: NutrientKey) {
        interactor.playHaptic(option: .selection)
        figures?.open(key)
    }

    func onFigureTyped(_ entry: KeypadEntry) {
        figures?.type(entry)
    }

    /// Without calories the food would still count for nothing. None at all, for water, is typed as 0.
    var canSaveFigures: Bool {
        guard let figures, !isSaving else { return false }
        return figures.hasChanges && figures.value(of: .calories) != nil
    }

    /// Meals it is in already keep what they were logged with.
    func onSaveFiguresPressed() {
        guard canSaveFigures, let food = figures?.fixedFood(now: .now) else { return }
        isSaving = true
        isAddingFigures = false
        interactor.trackEvent(event: Event.figuresStart)
        Task {
            defer { isSaving = false }
            do {
                try await interactor.saveFood(food)
                interactor.playHaptic(option: .success)
                interactor.trackEvent(event: Event.figuresSuccess)
            } catch {
                interactor.playHaptic(option: .error)
                router.showFailure(String(localized: "Unable to Save Food"), error: error)
                interactor.trackEvent(event: Event.figuresFail(error: error))
            }
        }
    }

#if !targetEnvironment(macCatalyst)
    func onReadLabelPressed() {
        interactor.playHaptic(option: .selection)
        isReadingLabel = true
        isAddingFigures = false
    }

    /// The camera is in the foot of this screen, under where the sheet was.
    func onFiguresDismissed() {
        guard isReadingLabel else { return }
        isReadingLabel = false
        scan = BarcodeScannerDelegate(
            onLabelRead: { [weak self] label in
                self?.labelNote = self?.figures?.problem(with: label)
                if self?.labelNote == nil { self?.figures?.read(label) }
            },
            onClose: { [weak self] in
                self?.scan = nil
                self?.isAddingFigures = true
            }
        )
    }
#endif

    // MARK: - A food it doesn't have

    /// What was searched for is most likely its name.
    func onCreatePressed() {
        let name = searchText.trimmingCharacters(in: .whitespacesAndNewlines)
        scan = nil
        router.showCreateFoodView(delegate: CreateFoodDelegate(name: name))
    }

#if !targetEnvironment(macCatalyst)
    /// A product that is known goes on to its amount.
    func onScanPressed() {
        scan = BarcodeScannerDelegate(
            onFoodFound: { [weak self] in self?.onFoodPressed($0) },
            onClose: { [weak self] in self?.scan = nil }
        )
    }

    /// What the label says fills in a new food.
    func onPhotographLabelPressed() {
        scan = BarcodeScannerDelegate(
            onLabelRead: { [weak self] in self?.router.showCreateFoodView(delegate: CreateFoodDelegate(label: $0)) },
            onClose: { [weak self] in self?.scan = nil }
        )
    }
#endif
}

extension FoodsPresenter {
    enum Event: LoggableEvent {
        case onAppear
        case onDisappear
        case filterChanged(Filter)
        case logStart
        case logSuccess
        case logFail(error: Error)
        case figuresOpened
        case figuresStart
        case figuresSuccess
        case figuresFail(error: Error)
        case favouriteStart
        case favouriteSuccess
        case favouriteFail(error: Error)
        case deleteStart
        case deleteSuccess
        case deleteFail(error: Error)

        var eventName: String {
            switch self {
            case .onAppear:       "FoodsView_Appear"
            case .onDisappear:    "FoodsView_Disappear"
            case .filterChanged:  "FoodsView_Filter_Changed"
            case .logStart:       "FoodsView_Log_Start"
            case .logSuccess:     "FoodsView_Log_Success"
            case .logFail:        "FoodsView_Log_Fail"
            case .figuresOpened:  "FoodsView_AddFigures_Opened"
            case .figuresStart:   "FoodsView_AddFigures_Start"
            case .figuresSuccess: "FoodsView_AddFigures_Success"
            case .figuresFail:    "FoodsView_AddFigures_Fail"
            case .favouriteStart:   "FoodsView_Favourite_Start"
            case .favouriteSuccess: "FoodsView_Favourite_Success"
            case .favouriteFail:    "FoodsView_Favourite_Fail"
            case .deleteStart:      "FoodsView_Delete_Start"
            case .deleteSuccess:    "FoodsView_Delete_Success"
            case .deleteFail:       "FoodsView_Delete_Fail"
            }
        }

        var parameters: [String: Any]? {
            switch self {
            case .filterChanged(let filter): ["filter": String(describing: filter)]
            case .logFail(let error), .figuresFail(let error), .favouriteFail(let error), .deleteFail(let error): error.eventParameters
            default: nil
            }
        }

        var type: LogType {
            switch self {
            case .logFail, .figuresFail, .favouriteFail, .deleteFail: .severe
            default: .analytic
            }
        }
    }
}
