//
//  RecipesPresenter.swift
//  Compound
//
//  Created by Andrew Coyle on 26/10/2025.
//

import Foundation

/// The user's own recipes.
@Observable
@MainActor
class RecipesPresenter {
    private let interactor: RecipesInteractor
    private let router: RecipesRouter

    enum Filter: CaseIterable {
        case all
        case favourites
        case quickest

        var title: String {
            switch self {
            case .all: String(localized: "recipes.all", defaultValue: "All")
            case .favourites: String(localized: "recipes.favorites", defaultValue: "Favorites")
            case .quickest: String(localized: "Quickest")
            }
        }
    }

    /// A recipe at the servings its + logs.
    struct Entry: Identifiable {
        let recipe: RecipeTemplateModel
        let item: MealItemModel
        let isFavourite: Bool

        var id: String { recipe.id }
    }

    var filter: Filter = .all
    var searchText = ""
    private(set) var isLogging = false
    private var logged = LoggedBefore()

    init(interactor: RecipesInteractor, router: RecipesRouter) {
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

    var isEmpty: Bool { interactor.userRecipeTemplates.isEmpty }

    /// Found by name, or by what is in it. One without times can't be called quick.
    var entries: [Entry] {
        let favourites = Set(interactor.foodLogSettings.favouriteRecipeIds)
        let query = searchText.trimmingCharacters(in: .whitespacesAndNewlines)
        let found = interactor.userRecipeTemplates.filter { recipe in
            query.isEmpty || ([recipe.name, recipe.description ?? ""] + recipe.ingredients.map(\.name))
                .contains { $0.localizedStandardContains(query) }
        }
        let shown: [RecipeTemplateModel]
        switch filter {
        case .all:
            shown = found.sorted(by: Self.byName)
        case .favourites:
            shown = found.filter { favourites.contains($0.id) }.sorted(by: Self.byName)
        case .quickest:
            shown = found.filter { $0.totalMinutes != nil }.sorted {
                let (one, other) = ($0.totalMinutes ?? 0, $1.totalMinutes ?? 0)
                return one == other ? Self.byName($0, $1) : one < other
            }
        }
        return shown.map { Entry(recipe: $0, item: logged.item(of: .recipe($0)), isFavourite: favourites.contains($0.id)) }
    }

    private static func byName(_ one: RecipeTemplateModel, _ other: RecipeTemplateModel) -> Bool {
        one.name.localizedStandardCompare(other.name) == .orderedAscending
    }

    // MARK: - What a tap does

    func onFilterChanged() {
        interactor.trackEvent(event: Event.filterChanged(filter))
    }

    func onRecipePressed(recipe: RecipeTemplateModel) {
        router.showRecipeDetailView(delegate: RecipeDetailDelegate(recipeTemplate: recipe))
    }

    /// What was searched for is most likely its name.
    func onCreatePressed() {
        let name = searchText.trimmingCharacters(in: .whitespacesAndNewlines)
        router.showCreateRecipeView(delegate: CreateRecipeDelegate(name: name))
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
                router.showFailure(String(localized: "Unable to Log Recipe"), error: error)
            }
        }
    }
}

extension RecipesPresenter {
    enum Event: LoggableEvent {
        case onAppear
        case onDisappear
        case filterChanged(Filter)
        case logStart
        case logSuccess
        case logFail(error: Error)

        var eventName: String {
            switch self {
            case .onAppear:       "RecipesView_Appear"
            case .onDisappear:    "RecipesView_Disappear"
            case .filterChanged:  "RecipesView_Filter_Changed"
            case .logStart:       "RecipesView_Log_Start"
            case .logSuccess:     "RecipesView_Log_Success"
            case .logFail:        "RecipesView_Log_Fail"
            }
        }

        var parameters: [String: Any]? {
            switch self {
            case .filterChanged(let filter): ["filter": String(describing: filter)]
            case .logFail(let error): error.eventParameters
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
