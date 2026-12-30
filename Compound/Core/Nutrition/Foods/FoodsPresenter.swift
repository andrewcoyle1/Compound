//
//  FoodsPresenter.swift
//  Compound
//
//  Created by Andrew Coyle on 26/10/2025.
//

import Foundation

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

        var id: String { food.id }
    }

    var filter: Filter = .all
    var searchText = ""
    private(set) var isLogging = false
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
        return shown.map { Entry(food: $0, item: logged.item(of: .food($0)), isFavourite: favourites.contains($0.id)) }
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
        router.showFoodAmountView(delegate: FoodAmountDelegate(pick: .food(food)))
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

    // MARK: - A food it doesn't have

    /// What was searched for is most likely its name.
    func onCreatePressed() {
        let name = searchText.trimmingCharacters(in: .whitespacesAndNewlines)
        router.showCreateFoodView(delegate: CreateFoodDelegate(name: name))
    }

#if !targetEnvironment(macCatalyst)
    /// A product that is known goes on to its amount.
    func onScanPressed() {
        var found: FoodModel?
        router.showBarcodeScannerView(delegate: BarcodeScannerDelegate(
            onFoodFound: { found = $0 },
            onDidDismiss: { [weak self] in
                if let found { self?.onFoodPressed(found) }
            }
        ))
    }

    /// What the label says fills in a new food.
    func onPhotographLabelPressed() {
        var label: FoodModel?
        router.showBarcodeScannerView(delegate: BarcodeScannerDelegate(
            onLabelRead: { label = $0 },
            onDidDismiss: { [weak self] in
                if let label { self?.router.showCreateFoodView(delegate: CreateFoodDelegate(label: label)) }
            }
        ))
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

        var eventName: String {
            switch self {
            case .onAppear:       "FoodsView_Appear"
            case .onDisappear:    "FoodsView_Disappear"
            case .filterChanged:  "FoodsView_Filter_Changed"
            case .logStart:       "FoodsView_Log_Start"
            case .logSuccess:     "FoodsView_Log_Success"
            case .logFail:        "FoodsView_Log_Fail"
            }
        }

        var parameters: [String: Any]? {
            switch self {
            case .filterChanged(let filter): ["filter": String(describing: filter)]
            case .logFail(error: let error): error.eventParameters
            default: nil
            }
        }

        var type: LogType {
            switch self {
            case .logFail: .severe
            default: .analytic
            }
        }
    }
}
