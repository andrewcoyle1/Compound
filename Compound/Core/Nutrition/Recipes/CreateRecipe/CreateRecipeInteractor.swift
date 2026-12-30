//
//  CreateRecipeInteractor.swift
//  Compound
//
//  Created by Andrew Coyle on 27/11/2025.
//

import SwiftUI

@MainActor
protocol CreateRecipeInteractor: GlobalInteractor {
    var currentUser: UserModel? { get }
    var foods: [FoodModel] { get }
    var userRecipeTemplates: [RecipeTemplateModel] { get }
    func saveRecipeTemplate(_ recipe: RecipeTemplateModel, image: PlatformImage?) async throws
}

extension CoreInteractor: CreateRecipeInteractor { }
