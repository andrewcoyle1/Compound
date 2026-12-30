import SwiftUI

@Observable
@MainActor
class HabitsPresenter {

    private let interactor: HabitsInteractor
    private let router: HabitsRouter
    private let calendar: Calendar
    private let now: Date

    private(set) var habit = Habit.trained
    private(set) var month: HabitMonth
    private var kept: [Habit: Set<Date>] = [:]

    init(interactor: HabitsInteractor, router: HabitsRouter, now: Date = Date(), calendar: Calendar = .current) {
        self.interactor = interactor
        self.router = router
        self.now = now
        self.calendar = calendar
        month = HabitMonth(containing: now, now: now, calendar: calendar)
    }

    // MARK: - What it shows

    var isThisMonth: Bool { calendar.isDate(month.start, equalTo: now, toGranularity: .month) }

    var keptCount: Int { count(of: habit) }

    func count(of habit: Habit) -> Int { month.count(in: kept[habit] ?? []) }

    func isKept(_ day: Date) -> Bool { kept[habit]?.contains(day) == true }
    func isToday(_ day: Date) -> Bool { calendar.isDate(day, inSameDayAs: now) }
    func isAhead(_ day: Date) -> Bool { day > now }

    /// The weekdays' letters, from the one this person's weeks start on.
    var weekdays: [String] {
        let names = calendar.veryShortStandaloneWeekdaySymbols
        let first = calendar.firstWeekday - 1
        return Array(names[first...] + names[..<first])
    }

    /// Weeks in a row at the training goal, and nil without a run to speak of.
    var streakText: String? {
        let weeks = interactor.weeklyStreak.weeks
        guard habit == .trained, isThisMonth, weeks > 0 else { return nil }
        return String(localized: "\(weeks) weeks in a row at your goal")
    }

    /// What there is to do about the one picked, until it is done today.
    var actionTitle: String? {
        guard isThisMonth, !isKept(calendar.startOfDay(for: now)) else { return nil }
        switch habit {
        case .trained: return String(localized: "Start Workout")
        case .weighedIn: return String(localized: "Weigh In")
        case .loggedFood: return String(localized: "Log Meal")
        }
    }

    var actionSymbol: String {
        switch habit {
        case .trained: return Symbol.start
        case .weighedIn, .loggedFood: return Symbol.add
        }
    }

    // MARK: - Actions

    func onViewAppear() {
        for habit in Habit.allCases {
            kept[habit] = Habit.days(
                of: habit,
                sessions: interactor.workoutSessions,
                measurements: interactor.bodyMeasurements,
                meals: interactor.userMeals,
                calendar: calendar
            )
        }
        interactor.trackScreenEvent(event: Event.onAppear)
    }

    func onViewDisappear() {
        interactor.trackEvent(event: Event.onDisappear)
    }

    func onHabitPicked(_ habit: Habit) {
        guard habit != self.habit else { return }
        self.habit = habit
        interactor.trackEvent(event: Event.picked(habit))
    }

    func onMonthPressed(by months: Int) {
        guard let date = calendar.date(byAdding: .month, value: months, to: month.start), date <= now else { return }
        month = HabitMonth(containing: date, now: now, calendar: calendar)
    }

    func onActionPressed() {
        switch habit {
        case .trained: router.showWorkoutsView(delegate: WorkoutsDelegate())
        case .weighedIn: router.showLogWeightView()
        case .loggedFood: router.showNutritionView()
        }
    }

    func onEveryDayPressed() {
        let color = Color.Metric.habits
        switch habit {
        case .trained: router.showWorkoutConsistencyView(delegate: WorkoutConsistencyDelegate(), themeColor: color)
        case .weighedIn: router.showWeighInConsistencyView(delegate: WeighInConsistencyDelegate(), themeColor: color)
        case .loggedFood: router.showFoodLoggingConsistencyView(delegate: FoodLoggingConsistencyDelegate(), themeColor: color)
        }
    }
}

extension HabitsPresenter {
    enum Event: LoggableEvent {
        case onAppear
        case onDisappear
        case picked(Habit)

        var eventName: String {
            switch self {
            case .onAppear:     return "HabitsView_Appear"
            case .onDisappear:  return "HabitsView_Disappear"
            case .picked:       return "HabitsView_Habit_Picked"
            }
        }

        var parameters: [String: Any]? {
            switch self {
            case .picked(let habit): return ["habit": habit.rawValue]
            case .onAppear, .onDisappear: return nil
            }
        }

        var type: LogType { .analytic }
    }
}
