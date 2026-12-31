//
//  NutritionPresenter.swift
//  Compound
//
//  Created by Andrew Coyle on 26/10/2025.
//

import SwiftUI

@Observable
@MainActor
final class NutritionPresenter {
    private let interactor: NutritionInteractor
    private let router: NutritionRouter
   
    // MARK: - The day

    /// The day picked. Nil is today, so that the screen moves on with it overnight.
    private var picked: Date?

    /// Where the new day's plates come in from: later days are to the right.
    private(set) var side: HorizontalEdge?

    var selectedDate: Date {
        get { picked ?? Date() }
        set {
            let calendar = Calendar.current
            let old = calendar.startOfDay(for: selectedDate)
            let new = calendar.startOfDay(for: newValue)
            picked = calendar.isDateInToday(newValue) ? nil : newValue
            guard old != new else { return }
            side = new > old ? .trailing : .leading
            poured = nil
        }
    }

    var isToday: Bool { picked == nil }

    var title: String {
        MealDay.title(of: selectedDate, now: Date())
    }

    func onDayPicked(_ day: Date) {
        interactor.trackEvent(event: Event.dayPicked)
        selectedDate = day
    }

    var isOffline: Bool { interactor.isOffline }

    var mealsForSelectedDate: [MealLogModel] {
        // Silent: computed local read; an empty day is the fallback.
        ((try? interactor.getMeals(for: selectedDate.dayKey)) ?? []).sorted { $0.date < $1.date }
    }

    var dailyTotals: DailyMacroTarget? {
        // Silent: computed local read; no totals shows as no data.
        try? interactor.getDailyTotals(dayKey: dayKey)
    }

    var dailyTarget: DailyMacroTarget? {
        dailyTarget(for: selectedDate)
    }

    private func dailyTarget(for date: Date) -> DailyMacroTarget? {
        interactor.currentDietPlan?.day(on: date)
    }

    // MARK: - The plates

    /// One place in the day's grid: a meal, or one that could be.
    struct Plate: Identifiable {
        let id: String
        var meal: MealLogModel?
        /// What is offered here, and what stays under a meal while it pours in over it.
        var offer: Offer?
        /// Logged, but the logger is still over it: it pours in once that has gone.
        var isWaiting = false

        var isFilled: Bool { meal != nil && !isWaiting }
    }

    enum Offer: Equatable {
        /// The same meal as this day last week.
        case mealAgain(MealDay.Repeat)
        /// Everything from the day before.
        case dayBefore([MealLogModel])
        /// One just deleted, in the space it left.
        case putBack(MealLogModel)
    }

    /// What has been deleted since this screen was opened. Leaving it closes their spaces.
    private(set) var deleted: [MealLogModel] = []

    /// The deleted meals of the day on show. One that is logged again, here or on another device, isn't.
    var deletedToday: [MealLogModel] {
        let there = Set(mealsForSelectedDate.map(\.mealId))
        return deleted.filter { $0.dayKey == dayKey && !there.contains($0.mealId) }
    }

    /// The offer just taken, so that its meal fills the very plate that offered it.
    private var poured: Pour?

    private struct Pour {
        let mealId: String
        let plateId: String
        let offer: Offer
    }

    /// A meal the logger has just saved.
    private var arrivingMealId: String?

    var plates: [Plate] {
        let meals = mealsForSelectedDate
        let gone = deletedToday
        var plates = (meals + gone).sorted { $0.date < $1.date }.map { meal in
            if gone.contains(where: { $0.mealId == meal.mealId }) {
                return Plate(id: meal.mealId, offer: .putBack(meal))
            }
            if let poured, poured.mealId == meal.mealId {
                return Plate(id: poured.plateId, meal: meal, offer: poured.offer)
            }
            return Plate(id: meal.mealId, meal: meal, isWaiting: meal.mealId == arrivingMealId)
        }
        if isToday, let again = MealDay.mealToRepeat(interactor.userMeals, now: Date()) {
            plates.append(Plate(id: Self.plateId(again), offer: .mealAgain(again)))
        }
        if meals.isEmpty, !mealsOfDayBefore.isEmpty {
            plates.append(Plate(id: "day-before", offer: .dayBefore(mealsOfDayBefore)))
        }
        return plates
    }

    private static func plateId(_ again: MealDay.Repeat) -> String {
        "again-\(again.meal.mealId)"
    }

    /// The day before's meals. A day's total from Apple Health is not a meal to copy.
    private var mealsOfDayBefore: [MealLogModel] {
        guard let dayBefore = Calendar.current.date(byAdding: .day, value: -1, to: selectedDate) else { return [] }
        // Silent: computed local read; nothing to copy is the fallback.
        let meals = (try? interactor.getMeals(for: dayBefore.dayKey)) ?? []
        return meals.filter { !$0.isHealthKitImport && !$0.items.isEmpty }.sorted { $0.date < $1.date }
    }

    /// "Last Tuesday's Breakfast".
    func title(of again: MealDay.Repeat) -> String {
        let weekday = again.meal.date.formatted(.dateTime.weekday(.wide))
        return String(localized: "Last \(weekday)'s \(again.name.title)")
    }

    var dayBeforeTitle: String {
        isToday ? String(localized: "All of Yesterday") : String(localized: "Copy Previous Day")
    }

    /// Set while an offer is being logged, so a second tap can't log it twice.
    private var isTakingOffer = false

    func onOfferPressed(_ offer: Offer) {
        guard !isTakingOffer, let authorId = interactor.currentUser?.userId else { return }
        let copies: [MealLogModel]
        switch offer {
        case .mealAgain(let again):
            interactor.trackEvent(event: Event.repeatPressed)
            let copy = again.meal.copied(to: again.time, authorId: authorId)
            poured = Pour(mealId: copy.mealId, plateId: Self.plateId(again), offer: offer)
            copies = [copy]
        case .dayBefore(let meals):
            interactor.trackEvent(event: Event.copyDayPressed(count: meals.count))
            copies = meals.map { $0.copied(toDay: selectedDate, authorId: authorId) }
        case .putBack(let meal):
            // The very meal, not a copy of it.
            copies = [meal]
        }
        isTakingOffer = true
        Task {
            defer { isTakingOffer = false }
            interactor.trackEvent(event: Event.saveMealStart)
            do {
                for copy in copies { try await interactor.addMeal(copy) }
                interactor.trackEvent(event: Event.saveMealSuccess)
                // One meal's plate gives its own tap as it fills.
                if case .dayBefore = offer { interactor.playHaptic(option: .success) }
            } catch {
                poured = nil
                interactor.playHaptic(option: .error)
                router.showFailure(String(localized: "Unable to Log Meal"), error: error)
                interactor.trackEvent(event: Event.saveMealFail(error: error))
            }
        }
    }

    /// What the settings leave on a meal's plate.
    var mealPlateShows: MealPlate.Shows {
        let settings = interactor.foodLogSettings
        return MealPlate.Shows(
            time: settings.showsFoodTimestamps,
            foods: !settings.hideFoodDetails,
            calories: !settings.hideFoodDetails && settings.showCaloriesInTimeline,
            macros: !settings.hideFoodDetails && settings.showMacrosInTimeline
        )
    }

    // MARK: - The foot

    var figure: MealDay.Figure {
        MealDay.figure(eaten: dailyTotals?.calories ?? 0, target: dailyTarget?.calories)
    }

    var showsFigure: Bool { interactor.foodLogSettings.showCaloriesRing }

    var macrosShown: MacroBars.Shown {
        let settings = interactor.foodLogSettings
        return MacroBars.Shown(protein: settings.showProteinRing, carbs: settings.showCarbsRing, fat: settings.showFatRing)
    }

    /// Whether the foot has any bar to tap for the day's figures.
    var showsMacros: Bool {
        let shown = macrosShown
        return dailyTarget != nil && (shown.protein || shown.carbs || shown.fat)
    }

    /// Something to copy or clear.
    var hasMeals: Bool { !mealsForSelectedDate.isEmpty }

    var showCalendarWeekBanner: Bool { interactor.foodLogSettings.showCalendarWeekBanner }

    var userImageUrl: String? { interactor.userImageUrl }

    var dayKey: String { selectedDate.dayKey }

    /// How long the logger takes to go, so that its meal pours in where it can be seen. Injectable so a
    /// test need not wait it out.
    private let arrivalDelay: Duration
    private let photoRoot: URL
    let defaults: UserDefaults
    /// Read by the screen again after each answer (`+Twins`).
    var answeredTwins = 0

    init(
        interactor: NutritionInteractor,
        router: NutritionRouter,
        arrivalDelay: Duration = .milliseconds(500),
        photoRoot: URL = .applicationSupportDirectory,
        defaults: UserDefaults = .standard
    ) {
        self.defaults = defaults
        self.photoRoot = photoRoot
        self.interactor = interactor
        self.router = router
        self.arrivalDelay = arrivalDelay
    }

    func onViewAppear(delegate: NutritionDelegate) {
        interactor.trackScreenEvent(event: Event.onAppear(delegate: delegate))
        refreshKeptPhotos()
        if offersMealReminders { reminderOffer.trackMealRemindersShown() }
        Task { await importFromAppleHealth() }
    }

    // MARK: - Meal reminders

    /// Set from the tap, so that the card goes at once. It comes back if the answer could not be saved.
    private var isAnsweringReminders = false

    private var reminderOffer: ReminderOfferFlow {
        ReminderOfferFlow(interactor: interactor, router: router, defaults: defaults)
    }

    /// The card stays, on today only, until it is answered here or on another device.
    var offersMealReminders: Bool {
        isToday && !isAnsweringReminders && reminderOffer.shouldOffer(.mealReminders)
    }

    func onMealRemindersAnswered(accepted: Bool) async {
        isAnsweringReminders = true
        defer { isAnsweringReminders = false }
        await reminderOffer.answer(.mealReminders, accepted: accepted)
    }

    /// Food logged in other apps comes in through Apple Health. HealthKit shows its sheet only the
    /// first time; a refusal leaves the import reading nothing.
    private func importFromAppleHealth() async {
        if interactor.canRequestHealthDataAuthorisation() {
            do {
                try await interactor.requestHealthKitAuthorisation(for: .nutrition)
            } catch {
                interactor.trackEvent(event: Event.healthAuthorisationFail(error: error))
            }
        }
        await interactor.syncNutritionFromHealthKit()
    }

    func onViewDisappear(delegate: NutritionDelegate) {
        deleted = []
        interactor.trackEvent(event: Event.onDisappear(delegate: delegate))
    }

    // MARK: - A meal

    func onViewMealPressed(_ meal: MealLogModel, namespace: Namespace.ID? = nil) {
        router.showMealDetailView(delegate: MealDetailDelegate(
            meal: meal,
            namespace: namespace,
            onDeleted: { [weak self] in self?.onMealDeleted($0) }
        ))
    }

    /// Logs the same foods again as a new meal at the current time, from whichever day the
    /// original is on. Copy Day does this for a whole day; most repeats are one meal.
    func onLogAgainPressed(_ meal: MealLogModel) {
        guard let authorId = interactor.currentUser?.userId else { return }
        let copy = meal.copied(to: Date(), authorId: authorId)
        Task {
            interactor.trackEvent(event: Event.saveMealStart)
            do {
                try await interactor.addMeal(copy)
                interactor.trackEvent(event: Event.saveMealSuccess)
                interactor.playHaptic(option: .success)
                // From another day the copy lands out of sight, on today; say where it went.
                if !Calendar.current.isDateInToday(selectedDate) {
                    interactor.showAppToast(AppToast(style: .success, message: String(localized: "Logged again today.")))
                }
            } catch {
                interactor.playHaptic(option: .error)
                router.showFailure(String(localized: "Unable to Log Meal"), error: error)
                interactor.trackEvent(event: Event.saveMealFail(error: error))
            }
        }
    }

    /// Nothing to ask first: its space stays, to put it back from.
    func onDeleteMealPressed(_ meal: MealLogModel) {
        deleteMeal(meal)
    }

    func deleteMeal(_ meal: MealLogModel) {
        Task {
            interactor.trackEvent(event: Event.saveMealStart)
            do {
                try await interactor.deleteMealAndSync(
                    id: meal.mealId,
                    dayKey: meal.dayKey,
                    authorId: meal.authorId
                )
                onMealDeleted(meal)
                interactor.trackEvent(event: Event.saveMealSuccess)
            } catch {
                router.showFailure(String(localized: "Unable to Delete Meal"), error: error)
                interactor.trackEvent(event: Event.saveMealFail(error: error))
            }
        }
    }

    /// A day's total from Apple Health comes back by itself, so it leaves no space.
    private func onMealDeleted(_ meal: MealLogModel) {
        guard !meal.isHealthKitImport else { return }
        deleted.removeAll { $0.mealId == meal.mealId }
        deleted.append(meal)
    }

    // MARK: - Going places

    func onProfilePressed(transitionId: String, namespace: Namespace.ID) {
        router.showProfileViewZoom(transitionId: transitionId, namespace: namespace)
    }

    func onCalendarPressed(transitionId: String, namespace: Namespace.ID) {
        router.showCalendarViewZoom(
            delegate: CalendarDelegate(
                selectedDate: selectedDate,
                onDateSelected: { [weak self] date in self?.onDayPicked(date) },
                markersByDay: { [weak self] in self?.calorieMarkersByDay() ?? [:] }
            ),
            onDismiss: nil,
            onDidDismiss: nil,
            transitionId: transitionId,
            namespace: namespace
        )
    }

    func onTimelineActionsPressed() {
        router.showTimelineActionsView(delegate: TimelineActionsDelegate(date: selectedDate))
    }

    func onNutritionOverviewPressed() {
        router.showNutritionOverviewView(delegate: NutritionOverviewDelegate(dayKey: dayKey))
    }

    func onSetTargetsPressed() {
        router.showYourPlanView(delegate: YourPlanDelegate())
    }

    func onFoodsPressed() {
        router.showFoodsView()
    }

    func onRecipesPressed() {
        router.showRecipesView()
    }

    // MARK: - Photos that wait for a signal

    private var keptPhotos: [KeptMealPhoto] = []

    /// Today shows every one, so that none is forgotten on the day it was taken.
    var keptPhotosShown: [KeptMealPhoto] {
        isToday ? keptPhotos : keptPhotos.filter { $0.date.dayKey == dayKey }
    }

    private var photoStore: KeptMealPhotos? {
        interactor.currentUser.map { KeptMealPhotos(userId: $0.userId, root: photoRoot) }
    }

    func refreshKeptPhotos() { keptPhotos = photoStore?.all ?? [] }

    func onKeptPhotoPressed(_ photo: KeptMealPhoto) {
        guard let userId = interactor.currentUser?.userId else { return }
        let meal = MealLogModel(mealId: photo.mealId, authorId: userId, dayKey: photo.date.dayKey, date: photo.date, items: [])
        openLogger(meal, mode: .kept(photo))
    }

    func onKeptPhotoDeleted(_ photo: KeptMealPhoto) {
        interactor.playHaptic(option: .selection)
        photoStore?.remove(mealId: photo.mealId)
        refreshKeptPhotos()
    }

    // MARK: - Log meal

    /// Now on today; on a past or future day, midday, so the meal lands on the day being looked at.
    /// `mode` opens the logger straight on one way of adding food.
    func onLogMealPressed(mode: AddMealStart? = nil) {
        guard let userId = interactor.currentUser?.userId else { return }
        let calendar = Calendar.current
        let date = isToday
            ? Date()
            : calendar.date(bySettingHour: 12, minute: 0, second: 0, of: selectedDate) ?? selectedDate
        openLogger(MealLogModel(authorId: userId, dayKey: date.dayKey, date: date, items: []), mode: mode)
    }

    /// A meal that was begun is asked about first, but for the photo's own.
    private func openLogger(_ newMeal: MealLogModel, mode: AddMealStart?) {
        guard let draft = interactor.draftMeal, draft.mealId != newMeal.mealId else {
            showLogger(interactor.draftMeal ?? newMeal, mode: mode)
            return
        }
        // A kept photo is of another meal than the one begun.
        let draftMode: AddMealStart? = if case .kept = mode { nil } else { mode }
        router.showDraftMealDialog(
            onContinue: { [weak self] in
                Task { @MainActor in self?.showLogger(draft, mode: draftMode) }
            },
            onStartNew: { [weak self] in
                Task { @MainActor in
                    do {
                        try self?.interactor.deleteDraftMeal()
                    } catch {
                        self?.interactor.trackEvent(event: Event.discardDraftFail(error: error))
                    }
                    self?.showLogger(newMeal, mode: mode)
                }
            }
        )
    }

    private func showLogger(_ meal: MealLogModel, mode: AddMealStart?) {
        router.showAddMealView(delegate: AddMealDelegate(
            mealLog: meal,
            opensOn: mode,
            onLogged: { [weak self] in self?.onMealLogged($0) },
            onGone: { [weak self] in self?.refreshKeptPhotos() }
        ))
    }

    private func onMealLogged(_ mealId: String) {
        arrivingMealId = mealId
        Task {
            try? await Task.sleep(for: arrivalDelay)
            if arrivingMealId == mealId { arrivingMealId = nil }
        }
    }

    // MARK: - The rings

    /// Going over the day's calorie goal by a little is not worth flagging, so the ring only
    /// reads as over once this allowance on top of the goal is used up too.
    static let calorieGrace: Double = 100

    /// Calories logged per day against that day's goal, in one pass. Per-day lookups went
    /// through `Date.dayKey`, which builds a `DateFormatter` on every call, once per visible
    /// calendar cell.
    ///
    /// A day with no goal in the plan falls back to a plain "something was logged" mark, since
    /// a ring with nothing to fill toward would read as 0%.
    func calorieMarkersByDay() -> [Date: CalendarDayMarker] {
        let calendar = Calendar.current
        let caloriesByDay = interactor.userMeals.reduce(into: [Date: Double]()) { calories, meal in
            calories[calendar.startOfDay(for: meal.date), default: 0] += meal.totalCalories
        }

        return caloriesByDay.reduce(into: [Date: CalendarDayMarker]()) { markers, entry in
            let (day, calories) = entry
            guard let goal = dailyTarget(for: day)?.calories, goal > 0 else {
                markers[day] = .count(1)
                return
            }
            markers[day] = .goalProgress(value: calories, goal: goal, grace: Self.calorieGrace)
        }
    }
}

extension NutritionPresenter {
    enum Event: LoggableEvent {
        case onAppear(delegate: NutritionDelegate)
        case onDisappear(delegate: NutritionDelegate)
        case saveMealStart
        case saveMealSuccess
        case saveMealFail(error: Error)
        case healthAuthorisationFail(error: Error)
        case discardDraftFail(error: Error)
        case dayPicked
        case repeatPressed
        case copyDayPressed(count: Int)

        var eventName: String {
            switch self {
            case .onAppear:         return "NutritionView_Appear"
            case .onDisappear:      return "NutritionView_Disappear"
            case .saveMealStart:    return "NutritionView_SaveMeal_Start"
            case .saveMealSuccess:  return "NutritionView_SaveMeal_Success"
            case .saveMealFail:     return "NutritionView_SaveMeal_Fail"
            case .healthAuthorisationFail:  return "NutritionView_HealthAuthorisation_Fail"
            case .discardDraftFail:         return "NutritionView_DiscardDraft_Fail"
            case .dayPicked:                return "NutritionView_Day_Picked"
            case .repeatPressed:            return "NutritionView_Repeat_Pressed"
            case .copyDayPressed:           return "NutritionView_CopyDay_Pressed"
            }
        }
        
        var parameters: [String: Any]? {
            switch self {
            case .onAppear(delegate: let delegate), .onDisappear(delegate: let delegate):
                return delegate.eventParameters
            case .saveMealFail(error: let error), .healthAuthorisationFail(error: let error), .discardDraftFail(error: let error):
                return error.eventParameters
            case .copyDayPressed(count: let count):
                return ["meal_count": count]
            default:
                return nil
            }
        }
        
        var type: LogType {
            switch self {
            case .saveMealFail:
                return .severe
            case .healthAuthorisationFail, .discardDraftFail:
                return .warning
            default:
                return .analytic
            }
        }
    }
}

// MARK: - Coach

extension NutritionPresenter {
    func onAskCoachPressed() {
        router.showCoach(context: CoachContext(
            kind: .nutritionDay,
            date: selectedDate.dayKey,
            title: selectedDate.formatted(date: .abbreviated, time: .omitted)
        ))
    }
}
