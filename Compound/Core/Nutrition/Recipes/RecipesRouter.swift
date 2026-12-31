//
//  RecipesRouter.swift
//  Compound
//
//  Created by Andrew Coyle on 27/11/2025.
//

@MainActor
protocol RecipesRouter: GlobalRouter {
    func showRecipeDetailView(delegate: RecipeDetailDelegate)
    func showCreateRecipeView(delegate: CreateRecipeDelegate)
}

extension CoreRouter: RecipesRouter { }
