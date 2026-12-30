//
//  MealDetailInteractor.swift
//  Compound
//
//  Created by Andrew Coyle on 27/11/2025.
//

@MainActor
protocol MealDetailInteractor: GlobalInteractor {
    var currentUser: UserModel? { get }
    var currentDietPlan: DietPlan? { get }
    var userMeals: [MealLogModel] { get }
    var foods: [FoodModel] { get }
    func getMeals(for dayKey: String) throws -> [MealLogModel]
    func addMeal(_ meal: MealLogModel) async throws
    func deleteMealAndSync(id: String, dayKey: String, authorId: String) async throws
}

extension CoreInteractor: MealDetailInteractor { }
