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
    func saveFood(_ ingredient: FoodModel, image: PlatformImage?) async throws
}

extension CoreInteractor: FoodsInteractor { }
