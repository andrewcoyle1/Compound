import SwiftUI

@Observable
@MainActor
class FoodLibraryPresenter {
    
    private let interactor: FoodLibraryInteractor
    private let router: FoodLibraryRouter
    
    var foodLibraryOption: FoodLibraryOption

    /// The query in the library's search field. It filters the favourites drawn here and is handed
    /// to the recipes and foods lists, which had no search of their own despite this comment
    /// saying so.
    var searchText: String = ""

    init(interactor: FoodLibraryInteractor, router: FoodLibraryRouter) {
        self.interactor = interactor
        self.router = router
        // Favourites are what the user keeps coming back to, so they open first once there are any.
        let settings = interactor.foodLogSettings
        self.foodLibraryOption = settings.favouriteFoodIds.isEmpty && settings.favouriteRecipeIds.isEmpty
            ? .recipes
            : .favourites
    }

    var searchPrompt: String {
        switch foodLibraryOption {
        case .recipes:      return String(localized: "Filter Recipes")
        case .foods:        return String(localized: "Filter Foods")
        case .favourites:   return String(localized: "Filter Favorites")
        }
    }

    /// Favourited recipes, resolved from the ids stored on the food log settings. Ids whose recipe
    /// has since been deleted are dropped rather than shown as blank rows.
    var favouriteRecipes: [RecipeTemplateModel] {
        let ids = Set(interactor.foodLogSettings.favouriteRecipeIds)
        return matching(interactor.userRecipeTemplates.filter { ids.contains($0.id) }) { $0.name }
    }

    var favouriteFoods: [FoodModel] {
        let ids = Set(interactor.foodLogSettings.favouriteFoodIds)
        return matching(interactor.foods.filter { ids.contains($0.id) }) { $0.name }
    }

    var hasFavourites: Bool {
        !interactor.foodLogSettings.favouriteRecipeIds.isEmpty
            || !interactor.foodLogSettings.favouriteFoodIds.isEmpty
    }

    private func matching<T>(_ items: [T], name: (T) -> String) -> [T] {
        let query = searchText.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        let filtered = query.isEmpty ? items : items.filter { name($0).lowercased().contains(query) }
        return filtered.sorted { name($0) < name($1) }
    }
    
    /// To its amount, like any other food, unless Quick Add is on: then at the amount last logged.
    func onFavouriteFoodPressed(_ food: FoodModel, delegate: FoodLibraryDelegate) {
        if interactor.foodLogSettings.quickAddEnabled, let onPick = delegate.onItemPick {
            interactor.playHaptic(option: .success)
            onPick(food.quickAddItem(lastLoggedIn: interactor.userMeals))
            return
        }
        showAmount(of: .food(food), delegate: delegate)
    }

    /// While logging, a favourite recipe goes to its amount, as every other recipe row does. Elsewhere, to its page.
    func onFavouriteRecipePressed(_ recipe: RecipeTemplateModel, delegate: FoodLibraryDelegate) {
        guard delegate.onItemPick != nil else {
            router.showRecipeDetailView(delegate: RecipeDetailDelegate(recipeTemplate: recipe))
            return
        }
        showAmount(of: .recipe(recipe), delegate: delegate)
    }

    private func showAmount(of pick: RecentPick, delegate: FoodLibraryDelegate) {
        router.showFoodAmountView(delegate: FoodAmountDelegate(
            pick: pick,
            plate: delegate.mealItems.wrappedValue,
            plateDate: delegate.plateDate,
            onPick: delegate.onItemPick,
            onLog: delegate.onLog
        ))
    }

    /// The prompt and the list both change with the tab; a stale query would filter the new list
    /// by something the user typed for the old one.
    func onLibraryOptionChanged() {
        interactor.playHaptic(option: .selection)
        searchText = ""
    }
}
