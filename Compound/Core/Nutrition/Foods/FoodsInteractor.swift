//
//  FoodsInteractor.swift
//  Compound
//
//  Created by Andrew Coyle on 27/11/2025.
//

@MainActor
protocol FoodsInteractor: LogsFoodInteractor {
    var foods: [FoodModel] { get }
    var foodLogSettings: FoodLogSettings { get }
    func setFavouriteFood(id: String, isFavourite: Bool) async throws
    func deleteFood(ingredientId: String) async throws
    func saveFood(_ ingredient: FoodModel) async throws
}

extension CoreInteractor: FoodsInteractor { }
