import SwiftUI

@MainActor
protocol RecipeListBuilderRouter: GlobalRouter {
    func showRecipeDetailView(delegate: RecipeDetailDelegate)
    func showCreateRecipeView(delegate: CreateRecipeDelegate)
    func showFoodAmountView(delegate: FoodAmountDelegate)
}

extension CoreRouter: RecipeListBuilderRouter { }
