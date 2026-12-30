import SwiftUI

@MainActor
protocol HabitsRouter: GlobalRouter {
    func showLogWeightView()
    func showNutritionView()
    func showWorkoutsView(delegate: WorkoutsDelegate)
    func showWeighInConsistencyView(delegate: WeighInConsistencyDelegate, themeColor: Color?)
    func showWorkoutConsistencyView(delegate: WorkoutConsistencyDelegate, themeColor: Color?)
    func showFoodLoggingConsistencyView(delegate: FoodLoggingConsistencyDelegate, themeColor: Color?)
}

extension CoreRouter: HabitsRouter { }
