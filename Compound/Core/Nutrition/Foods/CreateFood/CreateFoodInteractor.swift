//
//  CreateFoodInteractor.swift
//  Compound
//
//  Created by Andrew Coyle on 27/11/2025.
//

import SwiftUI

@MainActor
protocol CreateFoodInteractor: GlobalInteractor {
    var currentUser: UserModel? { get }
    var userRecipeTemplates: [RecipeTemplateModel] { get }
    func saveRecipeTemplate(_ recipe: RecipeTemplateModel) async throws
    func saveFood(_ ingredient: FoodModel) async throws
}

extension CoreInteractor: CreateFoodInteractor { }
