import SwiftUI

@MainActor
protocol FoodLibraryRouter: GlobalRouter {
    func showFoodAmountView(delegate: FoodAmountDelegate)
    func showCreateFoodView(delegate: CreateFoodDelegate)
    func showCreateRecipeView(delegate: CreateRecipeDelegate)
}

extension CoreRouter: FoodLibraryRouter { }
