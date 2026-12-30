import SwiftUI

@MainActor
protocol FoodLibraryRouter: GlobalRouter {
    func showFoodAmountView(delegate: FoodAmountDelegate)
    func showRecipeDetailView(delegate: RecipeDetailDelegate)
}

extension CoreRouter: FoodLibraryRouter { }
