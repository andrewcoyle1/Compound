import SwiftUI

@MainActor
protocol IngredientListBuilderRouter: GlobalRouter {
    func showCreateFoodView(delegate: CreateFoodDelegate)
    func showFoodAmountView(delegate: FoodAmountDelegate)
    func showRecipeIngredientAmountView(delegate: RecipeIngredientAmountDelegate)
}

extension CoreRouter: IngredientListBuilderRouter { }
