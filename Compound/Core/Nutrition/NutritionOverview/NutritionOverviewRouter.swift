import SwiftUI

@MainActor
protocol NutritionOverviewRouter: GlobalRouter {
    func showWeekStoryView(delegate: WeekStoryDelegate)
}

extension CoreRouter: NutritionOverviewRouter { }
