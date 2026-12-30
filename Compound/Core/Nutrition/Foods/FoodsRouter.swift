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
#if !targetEnvironment(macCatalyst)
    func showBarcodeScannerView(delegate: BarcodeScannerDelegate)
#endif
}

extension CoreRouter: FoodsRouter { }
