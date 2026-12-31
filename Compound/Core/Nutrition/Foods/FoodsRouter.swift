//
//  FoodsRouter.swift
//  Compound
//
//  Created by Andrew Coyle on 27/11/2025.
//

@MainActor
protocol FoodsRouter: GlobalRouter {
    func showFoodAmountView(delegate: FoodAmountDelegate)
    func showCreateFoodView(delegate: CreateFoodDelegate)
}

extension CoreRouter: FoodsRouter { }
