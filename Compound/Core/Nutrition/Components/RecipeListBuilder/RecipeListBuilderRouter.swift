import SwiftUI

@MainActor
protocol RecipeListBuilderRouter: GlobalRouter {
    func showRecipeDetailView(delegate: RecipeDetailDelegate)
    func showCreateRecipeView()
    func showFoodAmountView(delegate: FoodAmountDelegate)
}

extension CoreRouter: RecipeListBuilderRouter { }
