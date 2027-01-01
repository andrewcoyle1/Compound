import SwiftUI

@MainActor
protocol FoodLibraryInteractor: GlobalInteractor {
    var currentUser: UserModel? { get }
    var foods: [FoodModel] { get }
    var userRecipeTemplates: [RecipeTemplateModel] { get }
    var foodLogSettings: FoodLogSettings { get }
    var userMeals: [MealLogModel] { get }
}

extension CoreInteractor: FoodLibraryInteractor { }
