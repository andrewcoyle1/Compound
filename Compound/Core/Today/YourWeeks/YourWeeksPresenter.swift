//
//  YourWeeksPresenter.swift
//  Compound
//

import SwiftUI

@MainActor
protocol YourWeeksInteractor: GlobalInteractor {
    var currentUser: UserModel? { get }
    var workoutSessions: [WorkoutSessionModel] { get }
    var userMeals: [MealLogModel] { get }
}

extension CoreInteractor: YourWeeksInteractor { }

@MainActor
protocol YourWeeksRouter: GlobalRouter {
    func showWeekStoryView(delegate: WeekStoryDelegate)
}

extension CoreRouter: YourWeeksRouter { }

/// Every finished week with something in it, newest first, each a story to play again.
@Observable
@MainActor
class YourWeeksPresenter {

    private let interactor: YourWeeksInteractor
    private let router: YourWeeksRouter
    private let calendar: Calendar
    private let now: () -> Date

    /// Half a year.
    static let most = 26

    init(
        interactor: YourWeeksInteractor,
        router: YourWeeksRouter,
        calendar: Calendar = .current,
        now: @escaping () -> Date = { Date() }
    ) {
        self.interactor = interactor
        self.router = router
        self.calendar = calendar
        self.now = now
    }

    struct Week: Identifiable, Equatable {
        let start: Date
        let sessions: Int
        let goal: Int
        /// Working sets on each of its seven days.
        let sets: [Int]
        let loggedDays: Int

        var id: Date { start }
        var isFull: Bool { sessions >= goal }
    }

    var weeks: [Week] {
        guard let user = interactor.currentUser,
              let thisWeek = calendar.dateInterval(of: .weekOfYear, for: now()) else { return [] }
        let goal = CircleWeek.goal(for: user)
        let logged = Set(interactor.userMeals.map(\.dayKey))
        return (1...Self.most).compactMap { offset in
            guard let start = calendar.date(byAdding: .weekOfYear, value: -offset, to: thisWeek.start) else { return nil }
            let sessions = WorkoutSessionHighlights.sessions(of: user.userId, inWeekOf: start, history: interactor.workoutSessions, calendar: calendar)
            let days = (0..<7).compactMap { calendar.date(byAdding: .day, value: $0, to: start) }
            let loggedDays = days.filter { logged.contains($0.dayKey) }.count
            guard !sessions.isEmpty || loggedDays > 0 else { return nil }
            let sets = days.map { day in
                sessions.filter { calendar.isDate($0.dateCreated, inSameDayAs: day) }
                    .flatMap(\.exercises).flatMap(\.workingSets).filter { $0.completedAt != nil }.count
            }
            return Week(start: start, sessions: sessions.count, goal: goal, sets: sets, loggedDays: loggedDays)
        }
    }

    func onViewAppear() {
        interactor.trackScreenEvent(event: Event.onAppear)
    }

    func onWeekPressed(_ week: Week) {
        interactor.trackEvent(event: Event.weekPressed)
        router.showWeekStoryView(delegate: WeekStoryDelegate(week: .past(date: week.start)))
    }

    enum Event: LoggableEvent {
        case onAppear
        case weekPressed

        var eventName: String {
            switch self {
            case .onAppear:    return "YourWeeksView_Appear"
            case .weekPressed: return "YourWeeksView_Week_Press"
            }
        }

        var parameters: [String: Any]? { nil }
        var type: LogType { .analytic }
    }
}
