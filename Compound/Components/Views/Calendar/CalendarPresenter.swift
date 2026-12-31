//
//  CalendarPresenter.swift
//  Compound
//
//  Created by Andrew Coyle on 26/01/2026.
//

import SwiftUI

@Observable
@MainActor
class CalendarPresenter {

    private let interactor: CalendarInteractor
    private let router: CalendarRouter
    private let delegate: CalendarDelegate
    private let calendar: Calendar

    /// How far the pages go by themselves. An older day with something on it takes them further back.
    private static let monthsBack = 18
    private static let monthsForward = 6

    let months: [HabitMonth]
    let today: Date
    let selectedDay: Date
    /// The month on the page, by its first day.
    private(set) var shownMonth: Date
    /// What the month on the page came to.
    private(set) var food: MonthOfFood

    /// The same markers the week strip shows, so the two never disagree about a day.
    private let markers: [Date: CalendarDayMarker]

    init(
        interactor: CalendarInteractor,
        router: CalendarRouter,
        delegate: CalendarDelegate,
        now: Date = .now,
        calendar: Calendar = .current
    ) {
        self.interactor = interactor
        self.router = router
        self.delegate = delegate
        self.calendar = calendar
        let today = calendar.startOfDay(for: now)
        let selectedDay = calendar.startOfDay(for: delegate.selectedDate)
        let markers = delegate.markersByDay()
        let picked = HabitMonth(containing: selectedDay, now: now, calendar: calendar)
        self.today = today
        self.selectedDay = selectedDay
        self.markers = markers
        months = Self.months(from: ([selectedDay] + markers.keys).min(), reaching: selectedDay, now: now, calendar: calendar)
        shownMonth = picked.start
        food = MonthOfFood(days: picked.days, food: interactor.foodDays, today: today)
    }

    private static func months(from earliest: Date?, reaching latest: Date, now: Date, calendar: Calendar) -> [HabitMonth] {
        let thisMonth = HabitMonth(containing: now, now: now, calendar: calendar).start
        func away(_ date: Date?) -> Int {
            guard let date else { return 0 }
            let start = HabitMonth(containing: date, now: now, calendar: calendar).start
            return calendar.dateComponents([.month], from: thisMonth, to: start).month ?? 0
        }
        return (min(-monthsBack, away(earliest))...max(monthsForward, away(latest))).compactMap { offset in
            calendar.date(byAdding: .month, value: offset, to: thisMonth)
                .map { HabitMonth(containing: $0, now: now, calendar: calendar) }
        }
    }

    func onViewAppear() {
        interactor.trackScreenEvent(event: Event.onAppear)
    }

    func onViewDisappear() {
        interactor.trackEvent(event: Event.onDisappear)
    }

    // MARK: - The month

    var currentMonth: Date { month(by: 0, from: today) ?? today }
    var isThisMonth: Bool { shownMonth == currentMonth }

    /// The month so many pages from the one shown, or nil past either end.
    func month(by offset: Int) -> Date? {
        month(by: offset, from: shownMonth)
    }

    private func month(by offset: Int, from date: Date) -> Date? {
        guard let index = months.lastIndex(where: { $0.start <= date }), months.indices.contains(index + offset) else { return nil }
        return months[index + offset].start
    }

    func onMonthShown(_ start: Date) {
        guard start != shownMonth, let month = months.first(where: { $0.start == start }) else { return }
        shownMonth = start
        food = MonthOfFood(days: month.days, food: interactor.foodDays, today: today)
    }

    /// "December", and its year when that isn't this one.
    var title: String {
        calendar.isDate(shownMonth, equalTo: today, toGranularity: .year)
            ? shownMonth.formatted(.dateTime.month(.wide))
            : shownMonth.formatted(.dateTime.month(.wide).year())
    }

    /// One letter for each column.
    var weekdays: [String] {
        let names = calendar.veryShortStandaloneWeekdaySymbols
        return (0..<names.count).map { names[($0 + calendar.firstWeekday - 1) % names.count] }
    }

    // MARK: - A day

    func ring(for day: Date) -> DayRing {
        let marker = markers[day]
        return DayRing(
            id: day,
            letter: day.formatted(.dateTime.day()),
            spoken: day.formatted(.dateTime.weekday(.wide).month(.wide).day()),
            value: [day == today ? String(localized: "Today") : nil, marker?.accessibilityDescription ?? emptyValue(day)]
                .compactMap { $0 }
                .joined(separator: ", "),
            fraction: marker?.fraction ?? 0
        )
    }

    /// A day to come has no ring until something is planned on it: an empty one looks like a day missed.
    func hasRing(_ day: Date) -> Bool {
        day <= today || markers[day] != nil
    }

    private func emptyValue(_ day: Date) -> String? {
        day <= today ? String(localized: "Nothing Logged") : nil
    }

    func onDatePressed(_ day: Date) {
        router.dismissScreen()
        delegate.onDateSelected(day)
    }

    // MARK: - What the month came to

    var averageText: String {
        food.averageKcal.map { $0.formatted(.number.precision(.fractionLength(0))) } ?? Format.placeholder
    }

    var averageDetail: String {
        let name = shownMonth.formatted(.dateTime.month(.wide))
        return food.averageKcal == nil
            ? String(localized: "No full days in \(name)")
            : String(localized: "kcal a day in \(name)")
    }

    /// "17 of 21", or nil before any of its days is over.
    var loggedText: String? {
        food.over > 0 ? String(localized: "\(food.logged) of \(food.over)") : nil
    }
}

extension CalendarPresenter {
    enum Event: LoggableEvent {
        case onAppear
        case onDisappear

        var eventName: String {
            switch self {
            case .onAppear:     return "CalendarView_Appear"
            case .onDisappear:  return "CalendarView_Disappear"
            }
        }

        var parameters: [String: Any]? { nil }

        var type: LogType { .analytic }
    }
}
