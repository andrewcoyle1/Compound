import SwiftUI

@MainActor
protocol IngredientListBuilderRouter: GlobalRouter {
    func showCreateFoodView(delegate: CreateFoodDelegate)
    func showFoodAmountView(delegate: FoodAmountDelegate)
}

extension CoreRouter: IngredientListBuilderRouter { }
