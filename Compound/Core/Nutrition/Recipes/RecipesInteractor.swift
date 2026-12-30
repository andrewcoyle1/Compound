//
//  RecipesInteractor.swift
//  Compound
//
//  Created by Andrew Coyle on 27/11/2025.
//

@MainActor
protocol RecipesInteractor: LogsFoodInteractor {
    var userRecipeTemplates: [RecipeTemplateModel] { get }
    var foodLogSettings: FoodLogSettings { get }
}

extension CoreInteractor: RecipesInteractor { }
