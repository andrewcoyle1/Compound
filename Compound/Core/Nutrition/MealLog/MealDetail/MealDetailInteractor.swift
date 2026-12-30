//
//  MealDetailInteractor.swift
//  Compound
//
//  Created by Andrew Coyle on 27/11/2025.
//

@MainActor
protocol MealDetailInteractor: GlobalInteractor {
    func getMeals(for dayKey: String) throws -> [MealLogModel]
    func addMeal(_ meal: MealLogModel) async throws
    func deleteMealAndSync(id: String, dayKey: String, authorId: String) async throws
}

extension CoreInteractor: MealDetailInteractor { }
