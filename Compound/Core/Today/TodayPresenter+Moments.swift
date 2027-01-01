//
//  TodayPresenter+Moments.swift
//  Compound
//
//  The day's moments and what each one shows on the stage.
//

import SwiftUI

extension TodayPresenter {

    // MARK: - The day

    var moments: TodayMoments {
        let checklist = checklist
        let own = ownFinishedSessions
        let steps = checklist.items.first { $0.kind == .steps }
        return TodayMoments.build(
            TodayMoments.Input(
                workoutTimes: own.map(\.dateCreated),
                meals: interactor.userMeals,
                weighInTimes: weighIns.map(\.date),
                training: trainingStatus,
                trainedAt: sessionFinishedToday?.dateCreated,
                isFoodDone: checklist.items.first { $0.kind == .nutrition }?.isDone ?? false,
                steps: steps.map { ($0.isDone, stepGoal > 0 ? min(1, Double(stepsToday) / Double(stepGoal)) : 0) },
                hasSetUp: setUp != nil,
                hasCheckIn: dueCheckInWeekStart != nil,
                isOnBreak: interactor.openLoggingBreak != nil,
                offersHealth: showsStarter && !starter.done.contains(.appleHealth),
                isTrainingOnly: isTrainingOnly
            ),
            now: now()
        )
    }

    /// The picked moment, for as long as it is that day and still on the ribbon; else what is next.
    func shownMoment(of moments: TodayMoments, delegate: TodayDelegate) -> TodayMoment? {
        if let picked, picked.dayKey == now().dayKey, let moment = moments.all.first(where: { $0.id == picked.id }) {
            return moment
        }
        if picked == nil, let opensOn = delegate.opensOn, let moment = moments.all.first(where: { opensOn($0.kind) }) {
            return moment
        }
        return moments.opening(
            isUnderWay: isTodaysWorkoutUnderWay,
            isComplete: checklist.isComplete,
            isNew: isNew,
            isBack: greetsBack,
            opensSetUp: opensSetUp,
            now: now()
        )
    }

    func onMomentPicked(_ id: String, from shown: TodayMoment, in moments: TodayMoments) {
        guard let place = moments.all.firstIndex(where: { $0.id == id }) else { return }
        let isLater = place > (moments.all.firstIndex { $0.id == shown.id } ?? 0)
        interactor.trackEvent(event: Event.momentPicked(name: moments.all[place].eventName))
        picked = PickedMoment(dayKey: now().dayKey, id: id, isLater: isLater)
    }

    /// The day's name, or what the first day is called while nothing was ever logged.
    var title: String {
        guard !isFirstDay else { return String(localized: "Your First Day") }
        let day = now().formatted(.dateTime.weekday(.wide))
        return day.prefix(1).localizedUppercase + day.dropFirst()
    }

    /// Nothing was ever logged.
    var isNew: Bool {
        starter.done.isDisjoint(with: [.firstWorkout, .firstMeal, .firstWeighIn])
    }

    /// The day the account was made, with nothing logged yet. On a new phone the logs of an old account take a
    /// moment to arrive, and it must not be told it is new.
    private var isFirstDay: Bool {
        guard isNew else { return false }
        guard let created = interactor.currentUser?.creationDate else { return true }
        return Calendar.current.isDate(created, inSameDayAs: now())
    }

    // MARK: - After a long gap

    var comeback: TodayComeback? {
        TodayComeback.make(workoutTimes: ownFinishedSessions.map(\.dateCreated), now: now())
    }

    /// Said until it is answered with "Not Today", or a workout is done.
    var greetsBack: Bool {
        guard comeback != nil, let userId = interactor.userId else { return false }
        _ = defaultsRevision
        return defaults.string(forKey: Self.notTodayKey(userId)) != now().dayKey
    }

    static func notTodayKey(_ userId: String) -> String { "today_comeback_not_today_\(userId)" }

    /// Goes on to whatever else there is to do. The workout stays on the ribbon, without the hello.
    func onNotTodayPressed() {
        guard let userId = interactor.userId else { return }
        interactor.trackEvent(event: Event.notTodayPressed)
        defaults.set(now().dayKey, forKey: Self.notTodayKey(userId))
        defaultsRevision += 1
        // The days they picked would ask again in the hello's place.
        Task { await interactor.moveTrainingToTomorrow() }
        goOnFromWorkout()
    }

    /// The workout waits for another day, so what else is there?
    func goOnFromWorkout() {
        defaultsRevision += 1
        let next = moments.all.first { moment in
            guard !moment.isDone else { return false }
            switch moment.kind {
            case .checkIn, .weighIn, .nextMeal, .loggingBreak: return true
            default: return false
            }
        }
        guard let next else { return }
        picked = PickedMoment(dayKey: now().dayKey, id: next.id, isLater: true)
    }

    // MARK: - The week that is ready

    /// What the story is about to show.
    var weekFan: WeekFan.Content {
        let days = dueCheckInWeekStart.map {
            WeekStory.checkInDays(weekStart: $0, checkInWeekday: interactor.nutritionStrategySettings.checkInWeekday, today: now())
        } ?? WeekStory.finishedDays(before: now())
        let user = interactor.currentUser
        let story = WeekStory.build(WeekStory.Logs(
            sessions: interactor.workoutSessions,
            measurements: interactor.bodyMeasurements,
            meals: interactor.userMeals,
            userId: interactor.userId ?? "",
            goal: user.map(CircleWeek.goal(for:)) ?? CircleWeek.defaultGoal,
            targets: interactor.currentDietPlan?.week(of: days.week, calendar: days.calendar) ?? []
        ), week: days.week, calendar: days.calendar)
        var content = WeekFan.Content(
            workouts: String(localized: "\(story.review.sessionCount) of \(story.review.goal)"),
            imageName: Constants.exerciseImageName(for: "Barbell Bench Press")
        )
        if story.hasProteinTarget, !story.loggedDays.isEmpty {
            content.protein = WeekFan.Protein(
                days: story.enoughProteinDays,
                shares: story.days.map { day in
                    guard let target = day.target?.proteinGrams, target > 0 else { return 0 }
                    return min(1, day.proteinGrams / target)
                },
                isEnough: story.days.map(\.hasEnoughProtein)
            )
        }
        if let change = story.review.weightChangeKg, story.trend.count > 1 {
            content.weight = WeekFan.Weight(
                change: inUnit(change).formatted(.number.precision(.fractionLength(1)).sign(strategy: .always(includingZero: false))),
                unit: weightUnit.abbreviation,
                points: story.trend
            )
        }
        return content
    }

    /// The workout being done now, by name.
    var workoutUnderWay: String? { interactor.activeSession?.name }

    func onResumeWorkoutPressed() {
        router.showWorkoutTrackerView()
    }

    private var isTodaysWorkoutUnderWay: Bool {
        guard let template = todaysWorkoutTemplate, let active = interactor.activeSession else { return false }
        return active.workoutTemplateId == template.id
    }

    private var ownFinishedSessions: [WorkoutSessionModel] {
        interactor.workoutSessions.filter {
            $0.authorId == interactor.userId && $0.endedAt != nil && !$0.isRestDay && $0.deletedAt == nil
        }
    }

    // MARK: - Weigh-in

    /// Oldest first.
    private var weighIns: [BodyMeasurementEntry] {
        interactor.bodyMeasurements
            .filter { $0.deletedAt == nil && $0.weightKg != nil }
            .sorted { $0.date < $1.date }
    }

    struct WeighInStageContent: Equatable {
        /// Nil before the first weigh-in.
        var figure: String?
        var label = ""
        var isToday = false
        /// "−0.4 kg this week · goal −0.5 kg/wk"
        var change: String?
        /// The last 30 days, in the user's unit.
        var points: [TrendPoint] = []
    }

    static let weighInDaysShown = 30

    var weighInStage: WeighInStageContent {
        let weighIns = weighIns
        guard let latest = weighIns.last, let latestKg = latest.weightKg else { return WeighInStageContent() }
        let calendar = Calendar.current
        let isToday = calendar.isDate(latest.date, inSameDayAs: now())
        let unit = weightUnit.abbreviation
        let label: String
        if !isToday {
            label = String(localized: "\(unit) at your last weigh-in")
        } else if calendar.component(.hour, from: latest.date) < 12 {
            label = String(localized: "\(unit) this morning")
        } else {
            label = String(localized: "\(unit) today")
        }
        let from = calendar.date(byAdding: .day, value: -Self.weighInDaysShown, to: now()) ?? .distantPast
        let status = weighInStatus
        let change = [
            status.weekChangeKg.map { String(localized: "\(TodayChecklist.signedWeight($0, unit: weightUnit)) this week") },
            status.goalWeeklyChangeKg.map { String(localized: "goal \(TodayChecklist.signedWeight($0, unit: weightUnit))/wk") }
        ].compactMap { $0 }
        return WeighInStageContent(
            figure: inUnit(latestKg).formatted(.number.precision(.fractionLength(1))),
            label: label,
            isToday: isToday,
            change: change.isEmpty ? nil : change.joined(separator: " · "),
            points: weighIns.filter { $0.date >= from }.compactMap { entry in
                entry.weightKg.map { TrendPoint(date: entry.date, value: inUnit($0)) }
            }
        )
    }

    private func inUnit(_ kilograms: Double) -> Double {
        weightUnit == .pounds ? UnitConversion.kgToLbs(kilograms) : kilograms
    }

    // MARK: - Food

    struct FoodStageContent: Equatable {
        let figure: String
        let label: String
        /// What to eat next, or the protein still to go.
        let detail: String?
        /// Nil with no diet plan, and then there is nothing to be on the way to.
        let macros: FoodStageMacros?
    }

    struct FoodStageMacros: Equatable {
        let eaten: DailyMacroTarget
        let target: DailyMacroTarget
    }

    func foodStage(next meal: MealName?, isLast: Bool) -> FoodStageContent {
        let eaten = nutritionTotals ?? DailyMacroTarget(calories: 0, proteinGrams: 0, carbGrams: 0, fatGrams: 0)
        let isForDinner = meal == .dinner && isLast
        let detail = proteinGapText ?? (isForDinner ? nil : meal.map { String(localized: "\($0.title) is next.") })
        let whole = { (value: Double) in value.formatted(.number.precision(.fractionLength(0))) }
        guard let target = nutritionTarget, target.calories > 0 else {
            return FoodStageContent(figure: whole(eaten.calories), label: String(localized: "kcal logged today"), detail: detail, macros: nil)
        }
        let left = (target.calories - eaten.calories).rounded()
        let label: String
        if left < 0 {
            label = String(localized: "kcal over today's target")
        } else if isForDinner {
            label = String(localized: "kcal left for dinner")
        } else {
            label = String(localized: "kcal left today")
        }
        return FoodStageContent(figure: whole(abs(left)), label: label, detail: detail, macros: .init(eaten: eaten, target: target))
    }

    struct MealsStageContent: Equatable {
        let figure: String
        let label: String
        let rows: [StageRows.Row]
        /// The one meal, which opens; nil for several.
        let meal: MealLogModel?
    }

    /// As many rows as there is room for.
    static let mealRowsShown = 4

    /// One meal and its foods, or several and what each came to.
    func mealsStage(_ meals: [MealLogModel]) -> MealsStageContent {
        let calories = meals.reduce(0) { $0 + $1.totalCalories }
        let meal = meals.count == 1 ? meals.first : nil
        var rows: [(name: String, value: String)]
        let label: String
        if let meal {
            rows = meal.items.map { ($0.displayName, Format.kcal($0.calories ?? 0)) }
            switch MealName(at: meal.date) {
            case .breakfast: label = String(localized: "kcal at breakfast")
            case .lunch: label = String(localized: "kcal at lunch")
            case .dinner: label = String(localized: "kcal at dinner")
            case .snack: label = String(localized: "kcal in a snack")
            }
        } else {
            rows = meals.map { ($0.date.formatted(date: .omitted, time: .shortened), Format.kcal($0.totalCalories)) }
            label = String(localized: "kcal in \(meals.count) meals")
        }
        if rows.count > Self.mealRowsShown {
            let hidden = rows.count - (Self.mealRowsShown - 1)
            rows = Array(rows.prefix(Self.mealRowsShown - 1))
            rows.append((name: "+\(hidden.formatted())", value: ""))
        }
        return MealsStageContent(
            figure: calories.formatted(.number.precision(.fractionLength(0))),
            label: label,
            rows: rows.enumerated().map { StageRows.Row(id: $0.offset, name: $0.element.name, value: $0.element.value) },
            meal: meal
        )
    }

    func onSeeMealPressed(_ meal: MealLogModel) {
        router.showMealDetailView(delegate: MealDetailDelegate(meal: meal))
    }

    func onSeeFoodPressed() {
        DeepLink.tab(.nutrition).post()
    }

    // MARK: - Steps, training and the break

    func onSeeStepsPressed() {
        router.showStepsView(delegate: StepsDelegate(), themeColor: Color.Metric.steps)
    }

    func onSeeTrainingPressed() {
        DeepLink.tab(.training).post()
    }

    func onEndBreakPressed() {
        interactor.trackEvent(event: Event.endBreakPressed)
        Task {
            do {
                try await interactor.endLoggingBreak()
                interactor.trackEvent(event: Event.endBreakSuccess)
                interactor.playHaptic(option: .success)
            } catch {
                interactor.trackEvent(event: Event.endBreakFail(error: error))
                router.showFailure(String(localized: "Unable to End Your Break"), error: error)
            }
        }
    }

    // MARK: - Friends

    /// Who trained today, in the order they finished.
    var friendsTrainedToday: [UserModel] {
        TodaySocialPulse.trainedToday(sessions: interactor.followingWorkoutSessions, following: heardFriends)
    }

    /// Everyone followed but the ones muted.
    var heardFriends: [UserModel] {
        let settings = interactor.privateUserSettings
        return interactor.followingUsers.filter { !settings.hasMuted($0.userId) }
    }

    var followsNobody: Bool { interactor.followingUsers.isEmpty }

    /// A date in last week.
    var lastWeek: Date { Calendar.current.date(byAdding: .weekOfYear, value: -1, to: now()) ?? now() }

    /// "3 of 4 workouts · 2 PRs", what last week came to.
    var lastWeekText: String {
        let calendar = Calendar.current
        let week = lastWeek
        let userId = interactor.userId ?? ""
        let sessions = WorkoutSessionHighlights.sessions(of: userId, inWeekOf: week, history: interactor.workoutSessions, calendar: calendar)
        let goal = interactor.currentUser.map(CircleWeek.goal(for:)) ?? CircleWeek.defaultGoal
        let records = Set(sessions.flatMap {
            WorkoutSessionHighlights.personalRecords(in: $0, priorSessions: interactor.workoutSessions, limit: .max).map(\.exerciseName)
        }).count
        let workouts = String(localized: "\(sessions.count) of \(goal) workouts")
        return records > 0 ? "\(workouts) · \(String(localized: "\(records) PRs"))" : workouts
    }
}

/// What was tapped on the ribbon.
struct PickedMoment: Equatable {
    let dayKey: String
    let id: String
    /// Whether it is later in the day than the one shown before it.
    let isLater: Bool
}

extension TodayMoment {
    /// Its name for analytics.
    var eventName: String {
        switch kind {
        case .setUp: return "set_up"
        case .checkIn: return "check_in"
        case .weighIn: return "weigh_in"
        case .workout: return "workout"
        case .rest: return "rest"
        case .meals: return "meals"
        case .nextMeal: return "next_meal"
        case .program: return "program"
        case .loggingBreak: return "logging_break"
        case .health: return "health"
        case .steps: return "steps"
        }
    }
}
