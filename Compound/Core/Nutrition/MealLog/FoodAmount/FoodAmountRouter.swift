//
//  FoodAmountRouter.swift
//  Compound
//

@MainActor
protocol FoodAmountRouter: GlobalRouter { }

extension CoreRouter: FoodAmountRouter { }
