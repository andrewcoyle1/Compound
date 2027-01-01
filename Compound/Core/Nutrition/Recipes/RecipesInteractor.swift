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
    func setFavouriteRecipe(id: String, isFavourite: Bool) async throws
    func deleteRecipeTemplate(id: String) async throws
}

extension CoreInteractor: RecipesInteractor { }
