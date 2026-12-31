//
//  RecipeTemplateManager.swift
//  Compound
//
//  Created by Andrew Coyle on 24/09/2025.
//

import SwiftUI

@Observable
@MainActor
class RecipeTemplateManager {
    
    private let userRecipeTemplateSyncEngine: CollectionSyncEngine<RecipeTemplateModel>
    
    var userRecipeTemplates: [RecipeTemplateModel] {
        userRecipeTemplateSyncEngine.currentCollection
    }
    
    init(
        userRecipeTemplateSyncEngine: CollectionSyncEngine<RecipeTemplateModel>
    ) {
        self.userRecipeTemplateSyncEngine = userRecipeTemplateSyncEngine
    }
    
    func signIn() async {
        await userRecipeTemplateSyncEngine.startListening()
    }

    func signOut() {
        userRecipeTemplateSyncEngine.stopListening()
    }

    func saveRecipeTemplate(_ recipeTemplate: RecipeTemplateModel) async throws {
        try await userRecipeTemplateSyncEngine.saveDocument(recipeTemplate)
    }
    
    func deleteRecipeTemplate(id: String) async throws {
        try await userRecipeTemplateSyncEngine.deleteDocument(id: id)
    }
}
 
extension CoreInteractor {
    // MARK: RecipeTemplateManager
    
    var userRecipeTemplates: [RecipeTemplateModel] {
        recipeTemplateManager.userRecipeTemplates
    }
    
    func saveRecipeTemplate(_ recipe: RecipeTemplateModel) async throws {
        try await recipeTemplateManager.saveRecipeTemplate(recipe)
    }
    
    func deleteRecipeTemplate(id: String) async throws {
        try await recipeTemplateManager.deleteRecipeTemplate(id: id)
    }
}
