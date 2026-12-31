//
//  FoodAmountInteractor.swift
//  Compound
//

@MainActor
protocol FoodAmountInteractor: GlobalInteractor {
    var currentUser: UserModel? { get }
    var currentDietPlan: DietPlan? { get }
    var userMeals: [MealLogModel] { get }
    var foods: [FoodModel] { get }
    func getMeals(for dayKey: String) throws -> [MealLogModel]
    func addMeal(_ meal: MealLogModel) async throws
    func isFavouriteFood(id: String) -> Bool
    func setFavouriteFood(id: String, isFavourite: Bool) async throws
    func isFavouriteRecipe(id: String) -> Bool
    func setFavouriteRecipe(id: String, isFavourite: Bool) async throws
    func deleteFood(ingredientId: String) async throws
}

extension CoreInteractor: FoodAmountInteractor { }
