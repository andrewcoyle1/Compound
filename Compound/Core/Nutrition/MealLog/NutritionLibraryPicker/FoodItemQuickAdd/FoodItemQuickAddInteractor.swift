@MainActor
protocol FoodItemQuickAddInteractor: GlobalInteractor {
    var currentDietPlan: DietPlan? { get }
    var userMeals: [MealLogModel] { get }
    func getMeals(for dayKey: String) throws -> [MealLogModel]
}

extension CoreInteractor: FoodItemQuickAddInteractor { }
