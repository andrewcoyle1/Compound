//
//  FoodAmountRouter.swift
//  Compound
//

@MainActor
protocol FoodAmountRouter: GlobalRouter {
    func showCreateFoodView(delegate: CreateFoodDelegate)
    func showCreateRecipeView(delegate: CreateRecipeDelegate)
}

extension CoreRouter: FoodAmountRouter { }
