//
//  RecipeDetailRouter.swift
//  Compound
//
//  Created by Andrew Coyle on 27/11/2025.
//

@MainActor
protocol RecipeDetailRouter: GlobalRouter {
    func showCreateRecipeView(delegate: CreateRecipeDelegate)
}

extension CoreRouter: RecipeDetailRouter { }
