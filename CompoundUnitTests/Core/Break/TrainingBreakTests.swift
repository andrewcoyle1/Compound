//
//  TrainingBreakTests.swift
//  CompoundUnitTests
//

import Foundation
import Testing
@testable import Compound

/// A break has a date and ends by itself, and the ones before it are kept for the streak.
struct TrainingBreakTests {

    private static let calendar: Calendar = {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = .gmt
        calendar.firstWeekday = 2
        return calendar
    }()

    /// Friday, January 1, 2027, at noon.
    private static let now = Date(timeIntervalSince1970: 1_798_804_800)
    private static let today = calendar.startOfDay(for: now)

    private func day(_ days: Int) -> Date { Self.today.addingTimeInterval(Double(days) * 86_400) }

    private func settings(_ breaks: [TrainingBreak]? = nil) -> PrivateUserSettings {
        var settings = PrivateUserSettings()
        settings.trainingBreaks = breaks
        return settings
    }

    @Test("It runs from today up to the day back, and is over that morning")
    func start() {
        var settings = settings()
        settings.startBreak(until: day(14).addingTimeInterval(3_600), now: Self.now, calendar: Self.calendar)
        #expect(settings.trainingBreaks == [TrainingBreak(from: day(0), until: day(14))])
        #expect(settings.breakUntil(now: Self.now) == day(14))
        #expect(settings.breakUntil(now: day(14).addingTimeInterval(-1)) == day(14))
        #expect(settings.breakUntil(now: day(14)) == nil)
        #expect(settings.lastBreakEnd(by: day(14)) == day(14))
    }

    @Test("Starting one while away moves the day back, and keeps the ones before")
    func startAgain() {
        let old = TrainingBreak(from: day(-60), until: day(-50))
        var settings = settings([old, TrainingBreak(from: day(-3), until: day(4))])
        settings.startBreak(until: day(30), now: Self.now, calendar: Self.calendar)
        #expect(settings.trainingBreaks == [old, TrainingBreak(from: day(-3), until: day(30))])
    }

    @Test("Back early, it ends today, and one that began today was none")
    func end() {
        var long = settings([TrainingBreak(from: day(-3), until: day(4))])
        long.endBreak(now: Self.now, calendar: Self.calendar)
        #expect(long.trainingBreaks == [TrainingBreak(from: day(-3), until: day(0))])
        #expect(long.breakUntil(now: Self.now) == nil)

        var new = settings([TrainingBreak(from: day(0), until: day(4))])
        new.endBreak(now: Self.now, calendar: Self.calendar)
        // Not nil: a save merges, and would leave it there.
        #expect(new.trainingBreaks?.isEmpty == true)
    }

    @Test("The streak is never at risk in a week with a break in it")
    func notAtRisk() {
        func workout(_ days: Int) -> WorkoutSessionModel {
            WorkoutSessionModel(
                id: "\(days)", authorId: "me", name: "Push", dateCreated: day(days), endedAt: day(days).addingTimeInterval(600), exercises: []
            )
        }
        // Four last week, and one on Monday. Three days are left, and three are owed.
        let sessions = [-4, -7, -8, -9, -10].map(workout)
        let atRisk = WeeklyStreak.make(sessions: sessions, userId: "me", goal: 4, now: Self.now, calendar: Self.calendar)
        #expect(atRisk.state == .atRisk)
        let away = WeeklyStreak.make(
            sessions: sessions, userId: "me", goal: 4, breaks: [TrainingBreak(from: day(0), until: day(5))], now: Self.now, calendar: Self.calendar
        )
        #expect(away.state == .onTrack)
        #expect(away.weeks == atRisk.weeks)
    }
}

@MainActor
struct TakeBreakPresenterTests {

    private final class Interactor: SpyGlobalInteractor, TakeBreakInteractor {
        private(set) var started: [Date] = []
        func startBreak(until date: Date) async throws { started.append(date) }
    }

    private final class Router: TakeBreakRouter {
        let router: AnyRouter = TestRouting.anyRouter
    }

    @Test("Two weeks unless another length or day is picked")
    func length() async {
        let calendar = Calendar.current
        let today = calendar.startOfDay(for: .now)
        let interactor = Interactor()
        let presenter = TakeBreakPresenter(interactor: interactor, router: Router())
        #expect(presenter.days == 14)
        presenter.days = 7
        #expect(presenter.back == calendar.date(byAdding: .day, value: 7, to: today))
        #expect(presenter.range.lowerBound > today)

        presenter.onStartPressed()
        presenter.onStartPressed()
        #expect(await TestManagers.eventually { interactor.started.count == 1 })
        #expect(interactor.started == [presenter.back])
    }
}

@MainActor
struct FriendStatusManagerTests {

    @Test("Someone is away only until their day back")
    func away() async {
        let soon = Date().addingTimeInterval(86_400)
        let service = MockFriendStatusService(statuses: [
            "tom": FriendStatus(awayUntil: soon), "amy": FriendStatus(awayUntil: Date().addingTimeInterval(-60))
        ])
        let manager = FriendStatusManager(service: service)
        await manager.refresh(["tom", "amy", "bob"])
        #expect(manager.awayUntil("tom") == soon)
        #expect(manager.awayUntil("amy") == nil)
        #expect(manager.awayUntil("bob") == nil)

        try? manager.share(awayUntil: nil, userId: "tom")
        await manager.refresh(["tom"])
        #expect(manager.awayUntil("tom") == nil)
    }
}
