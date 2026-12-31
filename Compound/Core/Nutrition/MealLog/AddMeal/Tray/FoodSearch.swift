//
//  FoodSearch.swift
//  Compound
//

import SwiftUI

@MainActor
protocol FoodSearchInteractor: GlobalInteractor {
    func searchOpenFoodFacts(query: String) async throws -> [FoodModel]
    /// The user's own saved foods, searched on-device alongside Open Food Facts.
    var foods: [FoodModel] { get }
    var userRecipeTemplates: [RecipeTemplateModel] { get }
    var foodLogSettings: FoodLogSettings { get }
}

/// Finds a food by what is typed: the user's own foods and recipes at once, and Open Food Facts once the
/// typing stops.
@Observable
@MainActor
final class FoodSearch {

    private let interactor: FoodSearchInteractor

    private(set) var openFoodFactsFoods: [FoodModel] = []
    private(set) var isSearching = false

    /// Set when the last search could not be run at all. Empty results and a failed request are
    /// not the same thing, and "No results found" claims the food does not exist.
    private(set) var searchFailed = false
    /// Why the online results are missing, when the reason is that there is no connection.
    private(set) var searchFailedOffline = false

    var text = ""

    private var searchTask: Task<Void, Never>?

    /// How long typing has to stop before the query is sent. Long enough that a word typed at
    /// speed is one request, and injectable so a test can drive the debounce rather than wait it out.
    private let searchDebounce: Duration

    init(interactor: FoodSearchInteractor, searchDebounce: Duration = .milliseconds(700)) {
        self.interactor = interactor
        self.searchDebounce = searchDebounce
    }

    var query: String { text.trimmingCharacters(in: .whitespacesAndNewlines) }

    /// The user's own foods and recipes that match, foods by name or brand and recipes by name. They need
    /// no connection.
    var ownResults: [RecentPick] {
        let query = query
        guard !query.isEmpty else { return [] }
        let showsBranded = interactor.foodLogSettings.showBrandedFoods
        let foods = interactor.foods.filter {
            (showsBranded || $0.brandName == nil)
                && ($0.name.localizedStandardContains(query) || ($0.brandName?.localizedStandardContains(query) ?? false))
        }
        let recipes = interactor.userRecipeTemplates.filter { $0.name.localizedStandardContains(query) }
        return foods.prefix(Tray.mostMatches).map(RecentPick.food) + recipes.prefix(Tray.mostMatches).map(RecentPick.recipe)
    }

    /// Whether Open Food Facts is searched at all; the Food Log settings can turn it off.
    var searchesOnline: Bool { interactor.foodLogSettings.showOpenFoodFactsFoods }

    /// Open Food Facts results less the ones already in the library, which are listed above them.
    var onlineResults: [RecentPick] {
        let saved = Set(interactor.foods.map(\.ingredientId))
        return openFoodFactsFoods.filter { !saved.contains($0.ingredientId) }.map(RecentPick.food)
    }

    func onTextChanged() {
        // The cancelled task returns whenever its request does, so it can no longer be trusted to
        // put the spinner away.
        cancel()
        searchFailed = false
        searchFailedOffline = false
        let query = query
        guard !query.isEmpty, searchesOnline else {
            openFoodFactsFoods = []
            return
        }
        // The library's own results still show, and the failed state says why the online ones are missing.
        guard !interactor.isOffline else {
            openFoodFactsFoods = []
            searchFailed = true
            searchFailedOffline = true
            return
        }
        searchTask = Task {
            try? await Task.sleep(for: searchDebounce)
            guard !Task.isCancelled else { return }
            await search(for: query)
        }
    }

    func cancel() {
        searchTask?.cancel()
        isSearching = false
    }

    private func search(for query: String) async {
        isSearching = true
        do {
            let found = try await interactor.searchOpenFoodFacts(query: query)
            // Cancelling cannot recall a request already in flight, so a superseded search
            // still answers. Dropping it here is what keeps it off the newer query's results.
            guard !Task.isCancelled else { return }
            openFoodFactsFoods = interactor.foodLogSettings.showBrandedFoods ? found : found.filter { $0.brandName == nil }
        } catch {
            guard !Task.isCancelled else { return }
            interactor.trackEvent(event: Event.searchError(error: error))
            openFoodFactsFoods = []
            searchFailed = true
        }
        isSearching = false
    }
}

extension FoodSearch {
    enum Event: LoggableEvent {
        case searchError(error: Error)

        var eventName: String { "FoodSearch_SearchError" }

        var parameters: [String: Any]? {
            switch self {
            case .searchError(let error): return error.eventParameters
            }
        }

        var type: LogType { .severe }
    }
}
