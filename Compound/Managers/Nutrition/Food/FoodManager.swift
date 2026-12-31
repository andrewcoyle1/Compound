//
//  FoodManager.swift
//  Compound
//
//  Created by Andrew Coyle on 24/09/2025.
//

import SwiftUI

@Observable
@MainActor
class FoodManager {
    
    private let foodSyncEngine: CollectionSyncEngine<FoodModel>
    
    var foods: [FoodModel] {
        foodSyncEngine.currentCollection
    }
    
    init(foodSyncEngine: CollectionSyncEngine<FoodModel>) {
        self.foodSyncEngine = foodSyncEngine
    }
    
    func signIn() async {
        await foodSyncEngine.startListening()
    }
    
    func signOut() {
        foodSyncEngine.stopListening()
    }
    
    // MARK: - Method Aliases for Backward Compatibility
    
    func saveFood(_ ingredient: FoodModel) async throws {
        try await foodSyncEngine.saveDocument(ingredient)
    }
    
    func deleteFood(ingredientId id: String) async throws {
        try await foodSyncEngine.deleteDocument(id: id)
    }
}
 
extension CoreInteractor {
    // MARK: FoodManager
    
    var foods: [FoodModel] {
        foodManager.foods
    }
    
    func saveFood(_ ingredient: FoodModel) async throws {
        try await foodManager.saveFood(ingredient)
    }

    func deleteFood(ingredientId: String) async throws {
        try await foodManager.deleteFood(ingredientId: ingredientId)
    }
    }
