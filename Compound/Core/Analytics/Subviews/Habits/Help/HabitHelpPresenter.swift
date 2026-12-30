//
//  HabitHelpPresenter.swift
//  Compound
//

import SwiftUI

@MainActor
protocol HabitHelpInteractor: GlobalInteractor {
    var userId: String? { get }
    var bodyMeasurements: [BodyMeasurementEntry] { get }
    var userMeals: [MealLogModel] { get }
    var weighInReminder: WeighInReminder { get }
    func allowsReminders() async -> Bool
    func setWeighInReminder(_ reminder: WeighInReminder) async
    func remindOfFood(at date: Date) async
    func setFoodDayOff(_ weekday: Int?)
    func saveMeal(_ meal: MealLogModel) async throws
    func syncWeightFromHealthKit() async
}

extension CoreInteractor: HabitHelpInteractor { }

@MainActor
protocol HabitHelpRouter: GlobalRouter {
    func showLogWeightView(on date: Date)
    func dismissScreen()
}

extension CoreRouter: HabitHelpRouter { }

struct HabitHelpDelegate {
    enum Page {
        /// When to be asked to weigh in.
        case reminder
        /// The day of food that gets away.
        case lateDay(HabitLog.LateDay)
        /// A past day without a weigh-in.
        case missedWeighIn(Date)
    }

    let page: Page
}

/// Help with one habit: being asked, a day that gets away, and a weigh-in that wasn't written down.
@Observable
@MainActor
final class HabitHelpPresenter {

    enum LateChoice: Hashable {
        case copy, ask, off
    }

    struct DayCopy {
        let onto: Date
        let meals: [MealLogModel]
    }

    let page: HabitHelpDelegate.Page
    var reminder: WeighInReminder
    /// The minute they usually weigh in, where there are enough mornings to tell.
    let usualMinutes: Int?
    private(set) var choice = LateChoice.ask
    private(set) var askedHealth = false
    private(set) var isSaving = false

    private let interactor: HabitHelpInteractor
    private let router: HabitHelpRouter
    private let now: Date
    private let calendar: Calendar

    init(interactor: HabitHelpInteractor, router: HabitHelpRouter, delegate: HabitHelpDelegate, now: Date = Date(), calendar: Calendar = .current) {
        self.interactor = interactor
        self.router = router
        self.now = now
        self.calendar = calendar
        page = delegate.page
        let usual = WeighInReminder.usualMinutes(
            interactor.bodyMeasurements.filter { $0.deletedAt == nil && $0.weightKg != nil }.map(\.date), calendar: calendar
        )
        usualMinutes = usual
        var reminder = interactor.weighInReminder
        if !reminder.isOn, let usual { reminder.minutes = usual }
        self.reminder = reminder
        if copy != nil { choice = .copy }
    }

    func onViewAppear() { interactor.trackScreenEvent(event: Event.onAppear(page)) }

    // MARK: - When to weigh in

    var isReminderOn: Bool { interactor.weighInReminder.isOn }

    /// The time, as the wheel wants it.
    var time: Date {
        get { calendar.date(bySettingHour: reminder.minutes / 60, minute: reminder.minutes % 60, second: 0, of: now) ?? now }
        set { reminder.minutes = calendar.component(.hour, from: newValue) * 60 + calendar.component(.minute, from: newValue) }
    }

    func onRemindPressed() async {
        await saving {
            guard await allowed() else { return false }
            reminder.isOn = true
            await interactor.setWeighInReminder(reminder)
            return true
        }
    }

    func onStopRemindingPressed() async {
        await saving {
            reminder.isOn = false
            await interactor.setWeighInReminder(reminder)
            return true
        }
    }

    // MARK: - The day that gets away

    var lateDay: HabitLog.LateDay? {
        if case .lateDay(let day) = page { return day }
        return nil
    }

    /// "Saturday"
    var lateName: String { lateDay.map { calendar.weekdaySymbols[$0.weekday - 1] } ?? "" }

    /// The last of that day with nothing in it, and the food of the one before that has some.
    var copy: DayCopy? {
        guard let lateDay else { return nil }
        let today = calendar.startOfDay(for: now)
        let back = (calendar.component(.weekday, from: today) - lateDay.weekday + 7) % 7
        let days = (0..<HabitLog.weeksRead).compactMap { calendar.date(byAdding: .day, value: -back - $0 * 7, to: today) }
        guard let onto = days.first, meals(on: onto).isEmpty,
              let from = days.dropFirst().first(where: { !meals(on: $0).isEmpty }) else { return nil }
        return DayCopy(onto: onto, meals: meals(on: from))
    }

    private func meals(on day: Date) -> [MealLogModel] {
        interactor.userMeals.filter { $0.dayKey == day.dayKey && !$0.items.isEmpty }
    }

    var lateChoices: [LateChoice] { (copy == nil ? [] : [.copy]) + [.ask, .off] }

    /// Eight in the evening of the next one.
    var askDate: Date? {
        guard let lateDay else { return nil }
        return calendar.nextDate(after: now, matching: DateComponents(hour: 20, minute: 0, weekday: lateDay.weekday), matchingPolicy: .nextTime)
    }

    func onLateChoicePressed(_ picked: LateChoice) {
        choice = picked
        interactor.playHaptic(option: .selection)
    }

    func onLateActionPressed() async {
        interactor.trackEvent(event: Event.lateChosen(choice))
        await saving {
            switch choice {
            case .ask:
                guard let askDate, await allowed() else { return false }
                await interactor.remindOfFood(at: askDate)
            case .off:
                interactor.setFoodDayOff(lateDay?.weekday)
            case .copy:
                guard let copy, let userId = interactor.userId else { return false }
                do {
                    for meal in copy.meals {
                        try await interactor.saveMeal(meal.copied(toDay: copy.onto, authorId: userId, calendar: calendar))
                    }
                } catch {
                    interactor.trackEvent(event: Event.fail(error))
                    router.showAlert(title: String(localized: "Unable to Copy Day"), error: error)
                    return false
                }
            }
            return true
        }
    }

    // MARK: - A weigh-in that wasn't written down

    var missedDay: Date? {
        if case .missedWeighIn(let day) = page { return day }
        return nil
    }

    var missedName: String { missedDay?.formatted(.dateTime.weekday(.wide)) ?? "" }

    /// Health had it after all, or it was put in.
    var found: BodyMeasurementEntry? {
        guard let missedDay else { return nil }
        return interactor.bodyMeasurements.first { $0.deletedAt == nil && $0.weightKg != nil && calendar.isDate($0.date, inSameDayAs: missedDay) }
    }

    func onHealthPressed() async {
        guard !isSaving else { return }
        isSaving = true
        defer { isSaving = false }
        await interactor.syncWeightFromHealthKit()
        askedHealth = true
    }

    func onPutInPressed() {
        guard found == nil, let missedDay else {
            router.dismissScreen()
            return
        }
        let minutes = usualMinutes ?? WeighInReminder().minutes
        router.showLogWeightView(on: calendar.date(bySettingHour: minutes / 60, minute: minutes % 60, second: 0, of: missedDay) ?? missedDay)
    }

    func onLeavePressed() { router.dismissScreen() }

    private func allowed() async -> Bool {
        if await interactor.allowsReminders() { return true }
        router.showSimpleAlert(
            title: String(localized: "Notifications Are Off"),
            subtitle: String(localized: "Turn them on for Compound in iPhone Settings, then try again.")
        )
        return false
    }

    private func saving(_ work: () async -> Bool) async {
        guard !isSaving else { return }
        isSaving = true
        defer { isSaving = false }
        guard await work() else { return }
        interactor.playHaptic(option: .success)
        router.dismissScreen()
    }

    enum Event: LoggableEvent {
        case onAppear(HabitHelpDelegate.Page)
        case lateChosen(LateChoice)
        case fail(Error)

        var eventName: String {
            switch self {
            case .onAppear: return "HabitHelpView_Appear"
            case .lateChosen: return "HabitHelpView_LateDay_Chosen"
            case .fail: return "HabitHelpView_Fail"
            }
        }

        var parameters: [String: Any]? {
            switch self {
            case .onAppear(let page):
                switch page {
                case .reminder: return ["page": "reminder"]
                case .lateDay: return ["page": "late_day"]
                case .missedWeighIn: return ["page": "missed_weigh_in"]
                }
            case .lateChosen(let choice): return ["choice": String(describing: choice)]
            case .fail(let error): return error.eventParameters
            }
        }

        var type: LogType {
            if case .fail = self { return .severe }
            return .analytic
        }
    }
}
