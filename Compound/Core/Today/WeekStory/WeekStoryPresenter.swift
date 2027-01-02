//
//  WeekStoryPresenter.swift
//  Compound
//

import SwiftUI

/// The week's story, and inside it the weekly check-in: each question is asked in the chapter it is about.
///
/// The chapters are settled once, at the start. One that turned up halfway, because a weigh-in landed,
/// would move the finish line under someone already walking towards it.
@Observable
@MainActor
class WeekStoryPresenter {

    private let interactor: WeekStoryInteractor
    private let router: WeekStoryRouter
    private let calendar: Calendar
    private let now: () -> Date
    private let defaults: UserDefaults

    /// How stale a weigh-in may be before the story asks for a new one.
    static let weighInRecencyDays = 3
    /// A day under this share of expenditure is the one a fast check-in asks about: the share below which
    /// the engine already reads a day as partly logged.
    static let suspiciousIntakeFraction = ExpenditureEngine.Constants.partialDayFraction
    /// The days the still-learning squares show: how long the engine needs.
    static let learningDays = 21

    private(set) var story: WeekStory?
    private(set) var chapters: [WeekStory.Chapter] = []
    private(set) var chapter: WeekStory.Chapter = .trained
    /// Whether the chapter on screen comes after the one before it, for the side it comes in from.
    private(set) var isMovingOn = true
    private(set) var isSaving = false
    private(set) var isCompleted = false

    /// The week a check-in records as done. Nil when only looking back.
    private(set) var checkInWeekStart: Date?

    // The questions, and their answers so far.
    /// The days marked as missing something.
    private(set) var incompleteDays: Set<String> = []
    /// For each day with nothing logged, whether it was a fast. A day not answered isn't in it.
    private(set) var fasts: [String: Bool] = [:]
    private(set) var asksForWeighIn = false
    /// In the user's unit.
    var weight: Double = 70
    private(set) var breakStage: BreakStage = .none

    enum BreakStage { case none, asking, started }

    /// The days already answered for, on Today or in Habits, which aren't asked about again.
    private var answeredDays: Set<String> = []
    /// Yesterday, when it looks short. Today leaves it to the story on the morning a check-in comes due.
    private var shortYesterday: String?
    private var savedIncompleteDays: Set<String> = []
    private var savedFasts: [String: Bool] = [:]
    private var hasStarted = false

    init(
        interactor: WeekStoryInteractor,
        router: WeekStoryRouter,
        calendar: Calendar = .current,
        now: @escaping () -> Date = { Date() },
        defaults: UserDefaults = .standard
    ) {
        self.interactor = interactor
        self.router = router
        self.calendar = calendar
        self.now = now
        self.defaults = defaults
    }

    // MARK: - Lifecycle

    func onViewAppear(delegate: WeekStoryDelegate) {
        guard !hasStarted else { return }
        hasStarted = true
        switch delegate.week {
        case .checkIn(let weekStart):
            checkInWeekStart = weekStart
            let days = WeekStory.checkInDays(
                weekStart: weekStart,
                checkInWeekday: interactor.nutritionStrategySettings.checkInWeekday,
                today: now(),
                calendar: calendar
            )
            story = WeekStory.build(logs(week: days.week, calendar: days.calendar), week: days.week, calendar: days.calendar)
            loadAnswers()
        case .past(let date):
            story = WeekStory.build(logs(week: date, calendar: calendar), week: date, calendar: calendar)
        }
        chapters = settledChapters
        chapter = opening
        interactor.trackScreenEvent(event: Event.onAppear(isCheckIn: isCheckIn, chapters: chapters))
        interactor.trackEvent(event: Event.chapterShown(chapter: chapter))
    }

    func onViewDisappear() {
        interactor.trackEvent(event: Event.onDisappear(chapter: chapter, completed: isCompleted))
    }

    func onDismissPressed() {
        interactor.trackEvent(event: Event.dismissed(chapter: chapter))
        router.dismissScreen()
    }

    var isCheckIn: Bool { checkInWeekStart != nil }

    private func logs(week: Date, calendar: Calendar) -> WeekStory.Logs {
        let user = interactor.currentUser
        return WeekStory.Logs(
            sessions: interactor.workoutSessions,
            measurements: interactor.bodyMeasurements,
            meals: interactor.userMeals,
            userId: user?.userId ?? "",
            goal: user.map(CircleWeek.goal(for:)) ?? CircleWeek.defaultGoal,
            templates: Dictionary(interactor.allExercises.map { ($0.id, $0) }, uniquingKeysWith: { first, _ in first }),
            targets: interactor.currentDietPlan?.week(of: week, calendar: calendar) ?? []
        )
    }

    private func loadAnswers() {
        guard let story else { return }
        let answers = shortDayAnswers
        answeredDays = Set(story.days.map(\.dayKey).filter { key in
            answers?.isAnswered(key) == true || interactor.nutritionDayAnnotation(dayKey: key)?.isEmpty == false
        })
        shortYesterday = story.days.last.flatMap { day in
            ShortDayReading.make(
                day: day.date, meals: interactor.userMeals, foodDays: interactor.foodDays,
                target: interactor.currentDietPlan?.target(on: day.date, calendar: calendar)?.calories, calendar: calendar
            )?.dayKey
        }
        for day in story.days {
            guard let annotation = interactor.nutritionDayAnnotation(dayKey: day.dayKey) else { continue }
            if day.isLogged {
                if annotation.isPartiallyLogged { incompleteDays.insert(day.dayKey) }
            } else if annotation.isFastingDay {
                fasts[day.dayKey] = true
            }
        }
        savedIncompleteDays = incompleteDays
        savedFasts = fasts
        asksForWeighIn = interactor.nutritionStrategySettings.weighInEnabled && !hasRecentWeighIn
        if let latest = latestWeighInKg ?? interactor.currentUser?.submittedWeightKilograms { weight = inUnit(latest) }
    }

    // MARK: - The chapters

    private var settledChapters: [WeekStory.Chapter] {
        guard let story else { return [] }
        return WeekStory.Chapter.allCases.filter { chapter in
            switch chapter {
            case .trained: return true
            case .eaten: return !story.loggedDays.isEmpty || !fastQuestionDays.isEmpty
            case .weight: return story.review.latestWeightKg != nil || asksForWeighIn
            case .together: return story.canCompare
            case .target: return isCheckIn
            }
        }
    }

    /// A fast check-in opens at the first thing it has to ask, or at the target.
    private var opening: WeekStory.Chapter {
        guard isCheckIn, interactor.nutritionStrategySettings.fastCheckIn else { return chapters.first ?? .trained }
        return chapters.first { asks(in: $0) } ?? .target
    }

    private func asks(in chapter: WeekStory.Chapter) -> Bool {
        switch chapter {
        case .eaten: return !incompleteQuestionDays.isEmpty || !fastQuestionDays.isEmpty
        case .weight: return asksForWeighIn
        case .target: return true
        case .trained, .together: return false
        }
    }

    var chapterIndex: Int { chapters.firstIndex(of: chapter) ?? 0 }
    var isOnLastChapter: Bool { chapterIndex >= chapters.count - 1 }

    /// Turns by itself after a while, but never past a question or off the end.
    var turnsByItself: Bool { !isOnLastChapter && !(isCheckIn && asks(in: chapter)) }

    func onChapterPicked(_ picked: WeekStory.Chapter) {
        guard picked != chapter, chapters.contains(picked) else { return }
        leave { self.show(picked) }
    }

    /// A chapter's time is up. A tap may have turned to another in the same moment, which stays: only a tap
    /// finishes the story.
    func onTimePassed(on shown: WeekStory.Chapter) {
        guard shown == chapter, turnsByItself else { return }
        onNextPressed()
    }

    func onNextPressed() {
        guard !isOnLastChapter else {
            onFinishPressed()
            return
        }
        let next = chapters[chapterIndex + 1]
        leave { self.show(next) }
    }

    func onBackPressed() {
        guard chapterIndex > 0 else { return }
        let previous = chapters[chapterIndex - 1]
        leave { self.show(previous) }
    }

    /// Closes the story, and records the week as done when it was a check-in.
    func onFinishPressed() {
        leave { self.complete() }
    }

    private func show(_ new: WeekStory.Chapter) {
        isMovingOn = (chapters.firstIndex(of: new) ?? 0) > chapterIndex
        chapter = new
        interactor.trackEvent(event: Event.chapterShown(chapter: new))
    }

    // MARK: - What was eaten

    /// The days to name in the question: those under half of what is burned in a fast check-in, else those
    /// short of protein. Yesterday too when it looks short, and no day that was already answered for.
    var incompleteQuestionDays: [WeekStory.Day] {
        guard isCheckIn, interactor.nutritionStrategySettings.partialLoggingEnabled, let story else { return [] }
        let isFast = interactor.nutritionStrategySettings.fastCheckIn
        let least = interactor.currentExpenditure.kcal * Self.suspiciousIntakeFraction
        let short = Set(story.shortDays.map(\.dayKey))
        return story.loggedDays.filter { day in
            guard !answeredDays.contains(day.dayKey) else { return false }
            if day.dayKey == shortYesterday { return true }
            return isFast ? (day.intakeKcal ?? 0) < least : short.contains(day.dayKey)
        }
    }

    private var shortDayAnswers: ShortDayAnswers? {
        interactor.currentUser.map { ShortDayAnswers(defaults: defaults, userId: $0.userId) }
    }

    private var fastQuestionDays: [WeekStory.Day] {
        guard isCheckIn, interactor.nutritionStrategySettings.fastingEnabled, let story else { return [] }
        return story.days.filter { !$0.isLogged }
    }

    /// Asked about one day at a time: the first without an answer, or the last once all have one.
    var fastQuestionDay: WeekStory.Day? {
        fastQuestionDays.first { fasts[$0.dayKey] == nil } ?? fastQuestionDays.last
    }

    var canMarkDays: Bool { isCheckIn && interactor.nutritionStrategySettings.partialLoggingEnabled }

    func onDayPressed(_ day: WeekStory.Day) {
        guard canMarkDays, day.isLogged else { return }
        incompleteDays.formSymmetricDifference([day.dayKey])
    }

    func onFastAnswered(_ day: WeekStory.Day, isFast: Bool) {
        fasts[day.dayKey] = isFast
    }

    /// "Did you log everything on Wednesday and Saturday?"
    var incompleteQuestion: String? {
        let days = incompleteQuestionDays
        guard !days.isEmpty else { return nil }
        return String(localized: "Did you log everything on \(days.map(\.weekday).formatted(.list(type: .and)))?")
    }

    /// "2 days left out when we set your target"
    var leftOutText: String {
        incompleteDays.isEmpty
            ? String(localized: "Tap a day that is missing something.")
            : String(localized: "\(incompleteDays.count) days left out when we set your target")
    }

    /// Saves what has changed in the chapter on screen, then goes on. A failed save stays put, so nobody
    /// is left thinking an answer was kept that wasn't.
    private func leave(then proceed: @escaping () -> Void) {
        guard !isSaving else { return }
        let changed = changedAnnotations
        guard !changed.isEmpty else {
            proceed()
            return
        }
        perform("save_annotations") {
            try await self.interactor.saveNutritionDayAnnotations(changed)
            self.savedIncompleteDays = self.incompleteDays
            self.savedFasts = self.fasts
        } then: {
            proceed()
        }
    }

    /// Each answer over whatever else the day already says.
    private var changedAnnotations: [NutritionDayAnnotation] {
        guard let story, isCheckIn else { return [] }
        return story.days.compactMap { day in
            let key = day.dayKey
            let isIncomplete = incompleteDays.contains(key)
            let isFast = fasts[key] ?? false
            guard isIncomplete != savedIncompleteDays.contains(key) || isFast != (savedFasts[key] ?? false) else { return nil }
            let existing = interactor.nutritionDayAnnotation(dayKey: key)
            return NutritionDayAnnotation(
                dayKey: key,
                authorId: existing?.authorId ?? interactor.currentUser?.userId ?? "",
                isPartiallyLogged: isIncomplete,
                isFastingDay: isFast
            )
        }
    }

    // MARK: - Weight

    var weightUnit: WeightUnitPreference { interactor.currentUser?.submittedWeightUnitPreference ?? .kilograms }

    static let kilograms = RulerScale.bodyWeight
    static let pounds = RulerScale(range: 44...880, step: 0.1, marksPerNumber: 10)
    var weightScale: RulerScale { weightUnit == .pounds ? Self.pounds : Self.kilograms }

    func inUnit(_ kilograms: Double) -> Double {
        weightUnit == .pounds ? UnitConversion.kgToLbs(kilograms) : kilograms
    }

    private var weighIns: [BodyMeasurementEntry] {
        interactor.bodyMeasurements.filter { $0.deletedAt == nil && $0.weightKg != nil }
    }

    private var latestWeighIn: BodyMeasurementEntry? { weighIns.max { $0.date < $1.date } }
    private var latestWeighInKg: Double? { latestWeighIn?.weightKg }

    private var hasRecentWeighIn: Bool {
        guard let cutoff = calendar.date(byAdding: .day, value: -Self.weighInRecencyDays, to: calendar.startOfDay(for: now())) else { return false }
        return weighIns.contains { $0.date >= cutoff }
    }

    var weighInQuestion: String {
        guard let last = latestWeighIn else { return String(localized: "Your trend starts with the first one.") }
        let days = calendar.dateComponents([.day], from: calendar.startOfDay(for: last.date), to: calendar.startOfDay(for: now())).day ?? 0
        let date = days < 7
            ? last.date.formatted(.dateTime.weekday(.wide))
            : last.date.formatted(.dateTime.month(.abbreviated).day())
        return String(localized: "Your last one was \(date). A new one keeps your trend and this week's target right.")
    }

    private var isGoalReached: Bool {
        interactor.currentGoal.map { $0.status == .active && $0.isReached(weighIns: interactor.bodyMeasurements) } ?? false
    }

    /// "Your trend is 82.4 kg. Your goal pace is 0.4 kg a week."
    var weightText: String? {
        guard let latest = story?.review.latestWeightKg else { return nil }
        let trend = String(localized: "Your trend is \(Format.weight(kg: latest, unit: weightUnit)).")
        guard let goal = interactor.currentGoal, goal.status == .active, goal.signedWeeklyChangeKg != 0 else { return trend }
        if isGoalReached { return "\(trend) \(String(localized: "You reached your goal."))" }
        let pace = String(localized: "Your goal pace is \(Format.weight(kg: abs(goal.signedWeeklyChangeKg), unit: weightUnit)) a week.")
        return "\(trend) \(pace)"
    }

    func onLogWeightPressed() {
        guard !isSaving, let user = interactor.currentUser else { return }
        let kilograms = weightUnit == .pounds ? UnitConversion.lbsToKg(weight) : weight
        perform("log_weight") {
            let entry = BodyMeasurementEntry(authorId: user.userId, weightKg: kilograms, date: self.now())
            try await self.interactor.saveBodyMeasurement(bodyMeasurement: entry)
            try await self.interactor.updateWeight(userId: user.userId, weight: kilograms, weightUnitPreference: self.weightUnit)
        } then: {
            self.interactor.playHaptic(option: .success)
            self.finishWeighIn()
        }
    }

    func onSkipWeighInPressed() {
        guard !isSaving else { return }
        interactor.trackEvent(event: Event.weighInSkipped)
        finishWeighIn()
    }

    /// Goes on to the week's change, or past it when there is none to show.
    private func finishWeighIn() {
        asksForWeighIn = false
        if story?.review.weightChangeKg == nil { onNextPressed() }
    }

    // MARK: - The target

    var target: WeekStoryTarget {
        WeekStoryTarget(proposal: interactor.targetProposal, note: interactor.adherenceNote, estimate: interactor.currentExpenditure)
    }

    var currentTarget: DailyMacroTarget? { interactor.currentDietPlan?.days.average }
    var proposedTarget: DailyMacroTarget? { interactor.proposedDietPlan?.days.average }

    /// The last three weeks, oldest first, and whether each was logged.
    var learningDays: [Bool] {
        let logged = Set(interactor.userMeals.map(\.dayKey))
        let today = calendar.startOfDay(for: now())
        return (1...Self.learningDays).reversed().map { offset in
            calendar.date(byAdding: .day, value: -offset, to: today).map { logged.contains($0.dayKey) } ?? false
        }
    }

    /// A new target isn't judged until it is a week old (`TargetProposal`), so nothing can be said of how it fits.
    /// A check-in put off to Wednesday leaves it five days old at the next one.
    private var isTargetNew: Bool {
        guard let set = interactor.currentDietPlan?.createdAt else { return false }
        let age = calendar.dateComponents([.day], from: calendar.startOfDay(for: set), to: calendar.startOfDay(for: now())).day ?? 0
        return age < TargetProposal.minimumDaysBetweenChanges
    }

    /// Why nothing changes.
    var sameText: String {
        if isGoalReached { return String(localized: "You reached your goal. Your target stays as it is until you pick what's next in Progress.") }
        guard let change = story?.review.weightChangeKg, let goal = interactor.currentGoal, goal.status == .active,
              // Within a tenth of a kilogram, which is as finely as either is shown.
              goal.signedWeeklyChangeKg != 0, abs(change - goal.signedWeeklyChangeKg) <= 0.1 else {
            return isTargetNew
                ? String(localized: "Your target is less than a week old, so it stays for now.")
                : String(localized: "Your target still fits what you burn. Nothing needs to change.")
        }
        let amount = Format.weight(kg: abs(change), unit: weightUnit)
        return change < 0
            ? String(localized: "You lost \(amount) this week, which is your goal pace. Nothing needs to change.")
            : String(localized: "You gained \(amount) this week, which is your goal pace. Nothing needs to change.")
    }

    /// Taking the new target is the last thing the story does, so it finishes it too.
    func onAcceptTargetPressed() {
        guard !isSaving, let proposal = interactor.targetProposal else { return }
        interactor.trackEvent(event: Event.targetAccepted(proposal: proposal))
        perform("accept_proposal") {
            try await self.interactor.acceptTargetProposal()
        } then: {
            self.interactor.playHaptic(option: .success)
            self.complete()
        }
    }

    // MARK: - A break from logging

    var offersBreak: Bool {
        isCheckIn && interactor.nutritionStrategySettings.loggingBreakEnabled && interactor.openLoggingBreak == nil
    }

    func onTakeBreakPressed() { breakStage = .asking }
    func onNotNowPressed() { breakStage = .none }

    func onStartBreakPressed() {
        perform("start_logging_break") {
            try await self.interactor.startLoggingBreak()
        } then: {
            self.breakStage = .started
        }
    }

    func onEndBreakPressed() {
        perform("end_logging_break") {
            try await self.interactor.endLoggingBreak()
        } then: {
            self.breakStage = .none
        }
    }

    // MARK: - Saving

    /// Does the work and then what follows it, or stays put with an alert.
    private func perform(_ action: String, _ work: @escaping () async throws -> Void, then done: @escaping () -> Void) {
        guard !isSaving else { return }
        isSaving = true
        interactor.trackEvent(event: Event.saveStart(action: action))
        Task {
            do {
                try await work()
                interactor.trackEvent(event: Event.saveSuccess(action: action))
                isSaving = false
                done()
            } catch {
                isSaving = false
                interactor.trackEvent(event: Event.saveFail(action: action, error: error))
                router.showFailure(String(localized: "Unable to Save Your Answer"), error: error)
            }
        }
    }

    /// Records the week as done and closes. Closing part-way records nothing, so the week stays on Today.
    private func complete() {
        guard let weekStart = checkInWeekStart else {
            isCompleted = true
            router.dismissScreen()
            return
        }
        guard !isSaving else { return }
        isSaving = true
        Task {
            do {
                try await interactor.markCheckInCompleted(weekStart: weekStart)
                isCompleted = true
                isSaving = false
                // Asked and left as it was, so Today doesn't ask the same again.
                if let shortYesterday, incompleteQuestionDays.contains(where: { $0.dayKey == shortYesterday }) {
                    shortDayAnswers?.markAskedInStory(shortYesterday)
                }
                interactor.trackEvent(event: Event.completed(weekStart: weekStart))
                router.dismissScreen()
            } catch {
                isSaving = false
                interactor.trackEvent(event: Event.completeFail(error: error))
                router.showSimpleAlert(title: String(localized: "Unable to Complete Check-In"), subtitle: String(localized: "Please try again."))
            }
        }
    }

    // MARK: - Sharing and the coach

    func onSharePressed() {
        guard let story else { return }
        interactor.trackEvent(event: Event.sharePressed)
        guard let image = WeeklyReviewShareCardView.render(story.review) else {
            router.showSimpleAlert(title: String(localized: "Unable to create the image"), subtitle: String(localized: "Please try again."))
            return
        }
        router.showShareSheet(items: [image])
    }

    func onAskCoachPressed() {
        guard let story else { return }
        router.showCoach(context: isCheckIn
            ? CoachContext(kind: .checkIn, date: (checkInWeekStart ?? story.review.week.start).dayKey, title: String(localized: "Weekly Check-In"))
            : CoachContext(kind: .weeklyReview, date: story.review.week.start.dayKey, title: String(localized: "Weekly Review")))
    }
}
