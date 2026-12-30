//
//  CreateRecipeRouter.swift
//  Compound
//
//  Created by Andrew Coyle on 27/11/2025.
//

@MainActor
protocol CreateRecipeRouter: GlobalRouter {
    func showAddMealView(delegate: AddMealDelegate)
}

extension CoreRouter: CreateRecipeRouter { }
