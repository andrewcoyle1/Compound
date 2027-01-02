import SwiftUI

@MainActor
protocol HabitsRouter: GlobalRouter {
    /// A day, a year and the line are pages of this presenter, so its own screen stays.
    func dismissLastScreen()
    func showLogWeightView()
    func showWorkoutsView(delegate: WorkoutsDelegate)
    func showAddMealView(delegate: AddMealDelegate)
    func showWeeklyGoalView()
    func showHabitSetUpView(delegate: HabitSetUpDelegate)
    func showHabitHelpView(delegate: HabitHelpDelegate)
    func showHabitDayView(presenter: HabitsPresenter)
    func showHabitYearView(presenter: HabitsPresenter)
    func showHabitLineView(presenter: HabitsPresenter)
}

extension CoreRouter: HabitsRouter {

    func showHabitDayView(presenter: HabitsPresenter) {
        router.showScreen(.push) { _ in HabitDayView(presenter: presenter) }
    }

    func showHabitYearView(presenter: HabitsPresenter) {
        router.showScreen(.push) { _ in HabitYearView(presenter: presenter) }
    }

    func showHabitLineView(presenter: HabitsPresenter) {
        router.showScreen(.push) { _ in HabitLineView(presenter: presenter) }
    }
}
