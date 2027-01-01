import SwiftUI

/// Weigh-ins, workouts and food, week by week, against a line at enough. The day, the year and what the line
/// means are its other screens.
@Observable
@MainActor
class HabitsPresenter {

    let interactor: HabitsInteractor
    let router: HabitsRouter
    private let calendar: Calendar
    private let now: Date

    private(set) var log: HabitLog
    private(set) var habit = Habit.weighedIn
    /// The first day of the week that is read out at the top.
    private(set) var picked: Date
    /// The day of food that is asked about.
    private(set) var asked: Date?
    private(set) var answer = DayAnswer.ateMore
    private(set) var year: Int
    private(set) var isSaving = false
    /// The day of food that keeps getting away.
    private(set) var lateDay: HabitLog.LateDay?
    /// "7:15 AM", when they are asked to weigh in.
    private(set) var reminderTime: String?

    /// What a day of food can turn out to have been.
    enum DayAnswer: CaseIterable {
        case ateMore, wasEverything, notInFull
    }

    static let weeksShown = 8

    init(interactor: HabitsInteractor, router: HabitsRouter, now: Date = Date(), calendar: Calendar = .current) {
        self.interactor = interactor
        self.router = router
        self.now = now
        self.calendar = calendar
        log = Self.log(interactor, now: now, calendar: calendar)
        picked = calendar.dateInterval(of: .weekOfYear, for: now)?.start ?? now
        year = calendar.component(.year, from: now)
        habit = habits.first ?? .trained
    }

    private static func log(_ interactor: HabitsInteractor, now: Date, calendar: Calendar) -> HabitLog {
        HabitLog(
            sessions: interactor.workoutSessions,
            measurements: interactor.bodyMeasurements,
            food: interactor.foodDays,
            workoutGoal: interactor.weeklyStreak.goal,
            filledWeeks: interactor.weeklyStreak.filledWeeks,
            now: now,
            calendar: calendar
        )
    }

    // MARK: - What it shows

    /// The ones still on the screen.
    var habits: [Habit] {
        let settings = interactor.analyticsSettings
        return Habit.allCases.filter { !settings.isHidden($0) }
    }

    /// Nothing was ever logged.
    var isNew: Bool { habits.allSatisfy { log.first($0) == nil } }

    var week: HabitWeek { log.week(habit, containing: picked) }

    /// Eight weeks up to now, or up to the picked one where that is longer ago.
    var weeks: [HabitWeek] {
        let recent = log.weeks(habit, endingWith: now, count: Self.weeksShown)
        guard let first = recent.first, picked < first.id else { return recent }
        return log.weeks(habit, endingWith: picked, count: Self.weeksShown)
    }

    /// Under a tube: "Now", or the month where one begins.
    func label(_ week: HabitWeek) -> String? {
        if week.isNow { return String(localized: "Now") }
        let shown = weeks
        guard let place = shown.firstIndex(of: week) else { return nil }
        let month = calendar.component(.month, from: week.id)
        guard place == 0 || calendar.component(.month, from: shown[place - 1].id) != month else { return nil }
        // The one beside "Now" would run into it.
        return place == shown.count - 2 && shown.last?.isNow == true ? nil : week.id.formatted(.dateTime.month(.abbreviated))
    }

    var subtitle: String { week.isNow ? String(localized: "this week") : weekName(week) }

    func weekName(_ week: HabitWeek) -> String {
        String(localized: "week of \(week.id.formatted(.dateTime.month(.abbreviated).day()))")
    }

    /// "of 5 weigh-ins"
    var enoughText: String { Self.enoughText(week.enough, habit) }

    private static func enoughText(_ count: Int, _ habit: Habit) -> String {
        switch habit {
        case .weighedIn: return String(localized: "of \(count) weigh-ins")
        case .trained: return String(localized: "of \(count) workouts")
        case .loggedFood: return String(localized: "of \(count) days of food")
        }
    }

    /// How the week stands against the line, and never what it should have been.
    var standing: String {
        let week = week
        if week.isEnough {
            let over = week.count - week.enough
            return over > 0 ? String(localized: "Enough, and \(over) over") : String(localized: "That's enough")
        }
        guard week.isNow else {
            if week.isAway { return String(localized: "You took a break") }
            if week.isFilled { return String(localized: "A spare week filled the gap") }
            return week.isEmpty ? String(localized: "Nothing this week") : String(localized: "\(week.enough - week.count) short of the line")
        }
        if let first = log.first(habit), log.weekStart(first) == week.id {
            return String(localized: "Next week is your first full one")
        }
        let owed = week.enough - week.count
        let left = daysLeft(week)
        guard owed <= left else { return String(localized: "This week stays under the line") }
        return String(localized: "\(owed) more is enough, with \(String(localized: "\(left) days")) left")
    }

    /// The days still to come, with today where it can still count.
    private func daysLeft(_ week: HabitWeek) -> Int {
        let today = calendar.startOfDay(for: now)
        return week.days.count { $0 > today || ($0 == today && !week.isKept(today)) }
    }

    /// For somebody who can't see the tubes.
    func spoken(_ week: HabitWeek) -> String {
        let name = week.isNow ? String(localized: "this week") : weekName(week)
        return "\(name), \(week.count) \(Self.enoughText(week.enough, habit))"
    }

    // MARK: - What it means

    struct Note: Equatable {
        let title: String
        let detail: String
    }

    var note: Note {
        switch habit {
        case .weighedIn:
            return isMeasured
                ? Note(title: String(localized: "Your trend can be trusted"), detail: String(localized: "One missed day hardly moves it."))
                : Note(title: String(localized: "A trend needs a few"), detail: String(localized: "Your line gets steadier each week."))
        case .loggedFood:
            return isMeasured
                ? Note(title: String(localized: "Your burn is measured, not guessed"), detail: String(localized: "It uses the days you logged in full."))
                : Note(title: String(localized: "Your burn is still a guess"), detail: String(localized: "Three weeks of weigh-ins and full days turn it into a measurement."))
        case .trained:
            let weeks = interactor.weeklyStreak.weeks
            let detail = String(localized: "A week with nothing in it doesn't end a run. A short one does, once no spare is left.")
            return weeks > 0
                ? Note(title: String(localized: "\(weeks) weeks to the line in a row"), detail: detail)
                : Note(title: String(localized: "A run starts at the line"), detail: detail)
        }
    }

    var noteMethod: MethodInfo { habit == .trained ? .weeklySessionGoal : .habitLine }

    private var isMeasured: Bool { !interactor.currentExpenditure.isProvisional }

    // MARK: - What there is to do

    var actionTitle: String {
        switch habit {
        case .trained: return String(localized: "Start Workout")
        case .weighedIn: return String(localized: "Weigh In")
        case .loggedFood: return String(localized: "Log Food")
        }
    }

    var actionSymbol: String { habit == .trained ? Symbol.start : Symbol.add }

    /// One weigh-in a day is what counts, so today's done is done.
    var hasAction: Bool {
        habit != .weighedIn || !log.week(.weighedIn, containing: now).isKept(calendar.startOfDay(for: now))
    }

    func onActionPressed() { start(habit) }

    func start(_ habit: Habit) {
        switch habit {
        case .trained: router.showWorkoutsView(delegate: WorkoutsDelegate())
        case .weighedIn: router.showLogWeightView()
        case .loggedFood: logFood(on: now)
        }
    }

    /// A meal already begun is offered rather than thrown away.
    private func logFood(on day: Date) {
        guard let userId = interactor.userId else { return }
        let new = MealLogModel(authorId: userId, dayKey: day.dayKey, date: day, items: [])
        router.showAddMealView(delegate: AddMealDelegate(mealLog: interactor.draftMeal ?? new))
    }

    // MARK: - Actions

    func onViewAppear() {
        reload()
        interactor.trackScreenEvent(event: Event.onAppear)
    }

    /// Whatever was logged from here, or on another device.
    func reload() {
        log = Self.log(interactor, now: now, calendar: calendar)
        let late = log.lateDay(.loggedFood, now: now, calendar: calendar)
        // Said to be off, it isn't brought up again.
        lateDay = late?.weekday == interactor.foodDayOff ? nil : late
        let reminder = interactor.weighInReminder
        reminderTime = reminder.isOn
            ? calendar.date(bySettingHour: reminder.minutes / 60, minute: reminder.minutes % 60, second: 0, of: now)?
                .formatted(date: .omitted, time: .shortened)
            : nil
    }

    func onViewDisappear() {
        interactor.trackEvent(event: Event.onDisappear)
    }

    func onHabitPicked(_ habit: Habit) {
        guard habit != self.habit else { return }
        self.habit = habit
        interactor.trackEvent(event: Event.picked(habit))
    }

    func onWeekPressed(_ week: HabitWeek) {
        picked = week.id
    }

    func onThisWeekPressed() {
        picked = log.weekStart(now)
    }

    func onReminderPressed() {
        router.showHabitHelpView(delegate: HabitHelpDelegate(page: .reminder))
    }

    func onLateDayPressed() {
        guard let lateDay else { return }
        router.showHabitHelpView(delegate: HabitHelpDelegate(page: .lateDay(lateDay)))
    }

    /// "Saturday"
    var lateName: String { lateDay.map { calendar.weekdaySymbols[$0.weekday - 1] } ?? "" }

    func onLinePressed() {
        router.showHabitLineView(presenter: self)
    }

    func onGoalPressed() {
        router.showWeeklyGoalView()
    }

    func isShown(_ habit: Habit) -> Bool { habits.contains(habit) }

    /// Off the screen, and back. Nothing that was logged is touched, and one always stays.
    func onShownChanged(_ habit: Habit, isShown: Bool) async {
        guard isShown || habits.count > 1 else { return }
        var settings = interactor.analyticsSettings
        settings.setHidden(!isShown, habit)
        do {
            try await interactor.saveAnalyticsSettings(settings)
        } catch {
            interactor.trackEvent(event: Event.saveFail(error))
            router.showAlert(error: error)
            return
        }
        interactor.trackEvent(event: Event.shown(habit, isShown: isShown))
        if !isShown, self.habit == habit, let other = Habit.allCases.first(where: { !settings.isHidden($0) }) { self.habit = other }
    }

    // MARK: - A day of food

    /// A day gone by with too little logged can be said more about, and so can one already answered.
    func canAsk(about day: Date) -> Bool {
        guard habit == .loggedFood, day < calendar.startOfDay(for: now), !log.isInBreak(day) else { return false }
        if case .full = log.foodDay(day) { return false }
        return true
    }

    /// A day gone by without a weigh-in: the scale may have been stepped on all the same.
    func canPutIn(_ day: Date) -> Bool {
        habit == .weighedIn && day < calendar.startOfDay(for: now) && !week.isKept(day)
    }

    func canOpen(_ day: Date) -> Bool { canAsk(about: day) || canPutIn(day) }

    func onDayPressed(_ day: Date) {
        if canPutIn(day) {
            router.showHabitHelpView(delegate: HabitHelpDelegate(page: .missedWeighIn(day)))
            return
        }
        guard canAsk(about: day) else { return }
        ask(about: day)
        interactor.trackEvent(event: Event.dayOpened)
        router.showHabitDayView(presenter: self)
    }

    /// The question about one day of food. The energy balance asks it too.
    func ask(about day: Date) {
        habit = .loggedFood
        asked = calendar.startOfDay(for: day)
        switch log.foodDay(day) {
        case .fast: answer = .wasEverything
        case .leftOut: answer = .notInFull
        case .half, .nothing, .full: answer = .ateMore
        }
    }

    /// The week the day asked about is in.
    var askedWeek: HabitWeek { log.week(.loggedFood, containing: asked ?? now) }

    var askedName: String { asked?.formatted(.dateTime.weekday(.wide).month(.abbreviated).day()) ?? "" }

    var askedTitle: String {
        if asked.map(log.foodDay) == .nothing { return String(localized: "Nothing at all?") }
        return String(localized: "Was that everything?")
    }

    var askedDetail: String {
        guard let asked else { return "" }
        if case .half(let kcal) = log.foodDay(asked) {
            return String(localized: "You logged \(Format.kcal(kcal)), under half of what you burn.")
        }
        return String(localized: "Only a full day of food counts.")
    }

    func title(of answer: DayAnswer) -> String {
        switch answer {
        case .ateMore: return String(localized: "I ate more")
        case .wasEverything: return String(localized: "That was everything")
        case .notInFull: return String(localized: "Not logged in full")
        }
    }

    func detail(of answer: DayAnswer) -> String {
        switch answer {
        case .ateMore: return String(localized: "add the rest of the day")
        case .wasEverything: return String(localized: "it was a fast, count it")
        case .notInFull: return String(localized: "leave it out")
        }
    }

    func symbol(of answer: DayAnswer) -> String {
        switch answer {
        case .ateMore: return Symbol.add
        case .wasEverything: return Symbol.selected
        case .notInFull: return Symbol.hidden
        }
    }

    var answerTitle: String {
        switch answer {
        case .ateMore: return String(localized: "Add the Rest")
        case .wasEverything: return String(localized: "Count It")
        case .notInFull: return String(localized: "Leave It Out")
        }
    }

    func onAnswerPressed(_ answer: DayAnswer) {
        self.answer = answer
    }

    func onAnswerConfirmed() async {
        guard let asked, let userId = interactor.userId, !isSaving else { return }
        interactor.trackEvent(event: Event.dayAnswered(answer))
        guard answer != .ateMore else {
            logFood(on: asked)
            return
        }
        isSaving = true
        defer { isSaving = false }
        do {
            try await interactor.saveNutritionDayAnnotations([
                NutritionDayAnnotation(
                    dayKey: asked.dayKey, authorId: userId,
                    isPartiallyLogged: answer == .notInFull, isFastingDay: answer == .wasEverything
                )
            ])
        } catch {
            interactor.trackEvent(event: Event.saveFail(error))
            router.showAlert(error: error)
            return
        }
        interactor.playHaptic(option: .success)
        reload()
        router.dismissLastScreen()
    }

    // MARK: - A year

    var yearWeeks: [HabitWeek] { log.weeks(habit, inYear: year) }

    var yearReached: Int { yearWeeks.count(where: \.isEnough) }

    /// The year before, with how many of its weeks got there, while there was one.
    var yearBefore: (year: Int, reached: Int)? {
        let weeks = log.weeks(habit, inYear: year - 1)
        return weeks.isEmpty ? nil : (year - 1, weeks.count(where: \.isEnough))
    }

    var hasYearAfter: Bool { year < calendar.component(.year, from: now) }

    func onYearPressed() {
        year = calendar.component(.year, from: now)
        interactor.trackEvent(event: Event.yearOpened(habit))
        router.showHabitYearView(presenter: self)
    }

    func onYearMoved(by years: Int) {
        year += years
    }

    /// Back to the tubes, at that week.
    func onYearWeekPressed(_ week: HabitWeek) {
        picked = week.id
        router.dismissLastScreen()
    }

    func onDonePressed() {
        router.dismissLastScreen()
    }
}

extension HabitsPresenter {
    enum Event: LoggableEvent {
        case onAppear
        case onDisappear
        case picked(Habit)
        case shown(Habit, isShown: Bool)
        case dayOpened
        case trainingPlanPressed
        case dayAnswered(DayAnswer)
        case yearOpened(Habit)
        case saveFail(Error)

        var eventName: String {
            switch self {
            case .onAppear:     return "HabitsView_Appear"
            case .onDisappear:  return "HabitsView_Disappear"
            case .picked:       return "HabitsView_Habit_Picked"
            case .shown:        return "HabitsView_Habit_Shown"
            case .dayOpened:    return "HabitsView_Day_Opened"
            case .trainingPlanPressed: return "HabitsView_TrainingPlan_Press"
            case .dayAnswered:  return "HabitsView_Day_Answered"
            case .yearOpened:   return "HabitsView_Year_Opened"
            case .saveFail:     return "HabitsView_Save_Fail"
            }
        }

        var parameters: [String: Any]? {
            switch self {
            case .picked(let habit), .yearOpened(let habit): return ["habit": habit.rawValue]
            case .shown(let habit, let isShown): return ["habit": habit.rawValue, "is_shown": isShown]
            case .dayAnswered(let answer): return ["answer": String(describing: answer)]
            case .saveFail(let error): return error.eventParameters
            case .onAppear, .onDisappear, .dayOpened, .trainingPlanPressed: return nil
            }
        }

        var type: LogType {
            if case .saveFail = self { return .severe }
            return .analytic
        }
    }
}
