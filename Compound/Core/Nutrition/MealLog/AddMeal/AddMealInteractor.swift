//
//  AddMealInteractor.swift
//  Compound
//
//  Created by Andrew Coyle on 27/11/2025.
//

@MainActor
protocol AddMealInteractor: FoodSearchInteractor, MealEstimatesInteractor, CameraAccessInteractor {
    var currentDietPlan: DietPlan? { get }
    var userMeals: [MealLogModel] { get }
    /// The day's meals: what the plate is added to, and the micronutrients that a daily total of the four
    /// macros leaves out.
    func getMeals(for dayKey: String) throws -> [MealLogModel]
    func updateDraftMeal(_ draftMeal: MealLogModel) throws
    func deleteDraftMeal() throws
    func saveMeal(_ meal: MealLogModel) async throws
    func saveExternalFood(_ food: FoodModel) async
}

extension CoreInteractor: AddMealInteractor {
    func searchOpenFoodFacts(query: String) async throws -> [FoodModel] {
        try await openFoodFactsService.searchFoods(query: query)
    }
}
