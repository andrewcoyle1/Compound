@MainActor
protocol FoodItemQuickAddInteractor: GlobalInteractor {
    var currentDietPlan: DietPlan? { get }
    func getMeals(for dayKey: String) throws -> [MealLogModel]
}

extension CoreInteractor: FoodItemQuickAddInteractor { }
