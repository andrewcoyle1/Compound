//
//  SocialProfileBarTests.swift
//  CompoundUnitTests
//

import Foundation
import Testing
@testable import Compound

/// The bar of plates, the thirteen weeks and the one orange button on a profile.
@MainActor
struct SocialProfileBarTests {

    private let calendar = Calendar.current

    private func makeScreen() -> SocialProfilePresenterTests.Screen { SocialProfilePresenterTests().makeScreen() }

    private func own(_ screen: SocialProfilePresenterTests.Screen, isAsFriend: Bool = false) {
        screen.presenter.onViewAppear(delegate: SocialProfileDelegate(user: UserModel(userId: "me"), isAsFriend: isAsFriend))
    }

    private func friend(_ screen: SocialProfilePresenterTests.Screen, following: [String] = ["me"]) async {
        screen.interactor.currentUser = UserModel(userId: "me", followingIds: ["friend"])
        screen.presenter.onViewAppear(delegate: SocialProfileDelegate(user: UserModel(userId: "friend", submittedFirstName: "Maya", followingIds: following)))
        _ = await TestManagers.eventually { !screen.presenter.isLoadingSessions }
    }

    /// One a day, the last of them `endingAgo` days ago.
    private func daily(_ count: Int, author: String = "me", endingAgo: Int = 1, streak: ((Int) -> Int)? = nil) -> [WorkoutSessionModel] {
        (0..<count).map { index in
            var session = DashboardFixture.session(
                id: "\(author)-\(index)", author: author, name: "Day \(index + 1)",
                on: .now.addingTimeInterval(-Double(count - 1 - index + endingAgo) * 86_400)
            )
            session.weekStreakCount = streak?(index)
            return session
        }
    }

    // MARK: - Plates

    @Test("Plates go on in the order they were earned, with the next of each kind last")
    func platesInOrder() {
        let sessions = daily(30, streak: { $0 / 7 + 1 })
        let plates = ProfilePlate.bar(sessions: sessions.shuffled(), streak: 5)

        #expect(plates.map(\.id) == ["workouts-1", "workouts-10", "weeks-4", "workouts-25", "workouts-50", "weeks-10"])
        #expect(plates.map(\.milestone.isEarned) == [true, true, true, true, false, false])
        #expect(plates[1].workoutName == "Day 10")
        #expect(plates[1].day == sessions[9].dateCreated)
        #expect(plates[2].day == sessions[21].dateCreated)
        #expect(plates.suffix(2).map(\.left) == [20, 5])
        #expect(PlateBar.front(in: plates, id: nil) == 3)
        #expect(PlateBar.front(in: plates, id: "weeks-4") == 2)
    }

    /// A plate for weeks is counted from the run under way, not from the longest there was.
    @Test("An ended run keeps its plate, and the next is counted from now")
    func endedRun() {
        let plates = ProfilePlate.bar(sessions: daily(9, streak: { $0 == 3 ? 12 : 1 }), streak: 1)
        #expect(plates.first { $0.id == "weeks-10" }?.milestone.isEarned == true)
        #expect(plates.first { $0.id == "weeks-26" }?.left == 25)
    }

    @Test("Nobody new has a plate yet, and the first takes one workout")
    func noPlates() {
        let plates = ProfilePlate.bar(sessions: [], streak: 0)
        #expect(plates.map(\.id) == ["workouts-1", "weeks-4"])
        #expect(PlateBar.front(in: plates, id: nil) == 0)
        #expect(plates[0].caption() == "It takes one workout")
        #expect(plates[1].caption() == "4 to go")
    }

    @Test("A plate says the day and the workout that earned it")
    func captions() {
        let day = DashboardFixture.date(month: 12, day: 8)
        let soon = DashboardFixture.date(month: 12, day: 30)
        let later = calendar.date(byAdding: .year, value: 2, to: day) ?? day
        let workouts = ProfilePlate(milestone: Milestone(kind: .workouts, count: 100, isEarned: true), day: day, workoutName: "Leg Day")
        let weeks = ProfilePlate(milestone: Milestone(kind: .weeks, count: 10, isEarned: true), day: day, workoutName: "Leg Day")

        // In the order the phone's region writes a day.
        let date = day.formatted(.dateTime.month(.wide).day())
        let dated = day.formatted(.dateTime.month(.wide).day().year())

        #expect(workouts.caption(now: soon) == "\(date), Leg Day")
        #expect(workouts.caption(now: day) == "Today, Leg Day")
        #expect(workouts.caption(now: later) == "\(dated), Leg Day")
        #expect(weeks.caption(now: soon) == "In a row, on \(date)")
        #expect(weeks.caption(now: day) == "In a row, today")
    }

    @Test("Only the reader sees their plates")
    func platesArePrivate() async {
        let screen = makeScreen()
        screen.interactor.workoutSessions = daily(12)
        own(screen)
        #expect(!screen.presenter.plates.isEmpty)
        own(screen, isAsFriend: true)
        #expect(screen.presenter.plates.isEmpty)

        let other = makeScreen()
        other.interactor.remoteSessions = daily(12, author: "friend")
        await friend(other)
        #expect(other.presenter.plates.isEmpty)
        #expect(other.presenter.lastWorkout?.id == "friend-11")
    }

    // MARK: - Weeks

    @Test("There are thirteen whole weeks, ending with this one")
    func thirteenWeeks() {
        let now = DashboardFixture.date(day: 11)
        let sessions = [
            DashboardFixture.session(id: "now", on: now.addingTimeInterval(-60)),
            DashboardFixture.session(id: "first", on: TrainingWeek.firstDay(until: now)),
            DashboardFixture.session(id: "before", on: TrainingWeek.firstDay(until: now).addingTimeInterval(-1))
        ]
        let weeks = TrainingWeek.all(of: sessions, until: now)

        #expect(weeks.count == 13)
        #expect(weeks.first?.sessions.map(\.id) == ["first"])
        #expect(weeks.last?.sessions.map(\.id) == ["now"])
        #expect(weeks.reduce(0) { $0 + $1.sessions.count } == 2)
        #expect(zip(weeks, weeks.dropFirst()).allSatisfy { $0.interval.end == $1.interval.start })
    }

    @Test("A break is marked in the weeks with no workout, and not before it begins")
    func breakWeeks() throws {
        let now = DashboardFixture.date(day: 11)
        let week = calendar.weekRange(of: now).lowerBound
        let twoBack = try #require(calendar.date(byAdding: .weekOfYear, value: -2, to: week))
        let trained = DashboardFixture.session(id: "trained", on: twoBack.addingTimeInterval(3_600))
        let past = TrainingWeek.all(of: [trained], breaks: [TrainingBreak(from: twoBack, until: week)], until: now)
        #expect(past.map(\.isBreak).suffix(3) == [false, true, false])

        let planned = TrainingWeek.all(
            of: [], breaks: [TrainingBreak(from: now.addingTimeInterval(86_400), until: now.addingTimeInterval(5 * 86_400))], until: now
        )
        #expect(!planned.contains { $0.isBreak })
    }

    @Test("A week names its workouts once each")
    func weekWords() {
        let now = DashboardFixture.date(day: 11)
        let names = ["Push Day", "Leg Day", "Push Day"]
        let interval = calendar.dateInterval(of: .weekOfYear, for: now) ?? DateInterval()
        let sessions = names.enumerated().map { DashboardFixture.session(id: "\($0)", name: $1, on: interval.start.addingTimeInterval(Double($0) * 60)) }

        let week = TrainingWeek(interval: interval, sessions: sessions, isBreak: false)
        #expect(week.title(now: now) == "This week")
        #expect(week.title(now: now.addingTimeInterval(7 * 86_400)) == "Last week")
        #expect(week.detail == "Push Day × 2, Leg Day")
        #expect(TrainingWeek(interval: interval, sessions: [], isBreak: false).detail == "No workouts")
        #expect(TrainingWeek(interval: interval, sessions: [], isBreak: true).detail == "On a break")
    }

    @Test("One workout opens itself, and several open their week")
    func openingAWeek() throws {
        let screen = makeScreen()
        own(screen)
        let interval = DateInterval(start: .now, duration: 60)
        let sessions = daily(2)

        screen.presenter.onWeekOpened(TrainingWeek(interval: interval, sessions: [sessions[0]], isBreak: false))
        #expect(screen.router.shown == ["session:me-0"])
        #expect(screen.router.week == nil)

        screen.presenter.onWeekOpened(TrainingWeek(interval: interval, sessions: sessions, isBreak: false))
        let week = try #require(screen.router.week)
        #expect(week.isOwn && week.canOpen)
    }

    /// Thirty workouts used to be all that was read, which is six weeks for someone who trains five times a week.
    @Test("A friend's workouts are read from the first of the thirteen weeks")
    func friendsWeeksAreWhole() async {
        let screen = makeScreen()
        screen.interactor.remoteSessions = daily(80, author: "friend")
        await friend(screen)

        #expect(screen.interactor.fetchedSince == TrainingWeek.firstDay())
        #expect(screen.presenter.weeks.allSatisfy { !$0.sessions.isEmpty || $0.id == screen.presenter.weeks.first?.id || $0.id == screen.presenter.weeks.last?.id })
        #expect(screen.presenter.weeksCounted == 13)
    }

    @Test("Someone new is counted from their first week")
    func weeksCounted() {
        let screen = makeScreen()
        screen.interactor.workoutSessions = [DashboardFixture.session(id: "a", on: .now.addingTimeInterval(-60))]
        own(screen)
        #expect(screen.presenter.weeksCounted <= 2)
        screen.interactor.workoutSessions = daily(300)
        #expect(screen.presenter.weeksCounted == 13)
    }

    /// What is on the phone stays when the rest can't be read.
    @Test("With no connection a friend's last workout is still there")
    func offline() async {
        let screen = makeScreen()
        screen.interactor.localSessions = daily(2, author: "friend")
        screen.interactor.sessionsError = DashboardTestError.failed
        await friend(screen)

        #expect(screen.presenter.lastWorkout?.id == "friend-1")
        #expect(screen.presenter.loadSessionsFailed)
        #expect(!screen.presenter.hasLoadedSessions)
    }

    // MARK: - Streak and breaks

    @Test("A friend's streak goes once they have stopped or are away")
    func friendsStreak() async {
        let screen = makeScreen()
        screen.interactor.remoteSessions = daily(2, author: "friend", endingAgo: 0, streak: { _ in 9 })
        await friend(screen)
        #expect(screen.presenter.streak == 9)
        screen.interactor.friendsAway = ["friend": .now.addingTimeInterval(86_400)]
        #expect(screen.presenter.streak == nil)
        #expect(screen.presenter.awayUntil != nil)

        let stopped = makeScreen()
        stopped.interactor.remoteSessions = daily(2, author: "friend", endingAgo: 20, streak: { _ in 9 })
        await friend(stopped)
        #expect(stopped.presenter.streak == nil)
    }

    @Test("The reader's break says their weeks are safe")
    func ownBreak() {
        let screen = makeScreen()
        screen.interactor.weeklyStreak = .fixture(weeks: 12)
        screen.interactor.breakUntil = .now.addingTimeInterval(10 * 86_400)
        own(screen)
        #expect(screen.presenter.breakDetail.hasSuffix("Your 12 weeks are safe."))
        screen.interactor.weeklyStreak = .fixture(weeks: 1)
        #expect(!screen.presenter.breakDetail.contains("safe"))
    }

    // MARK: - The one orange button

    @Test("There is one thing to do at a time")
    func mainAction() {
        let screen = makeScreen()
        screen.interactor.auth = UserAuthInfo(uid: "me", isAnonymous: true)
        own(screen)
        #expect(screen.presenter.mainAction == .startFirstWorkout)

        screen.interactor.workoutSessions = daily(3)
        #expect(screen.presenter.mainAction == .keepWithAccount)

        screen.interactor.workoutSessions = daily(1, endingAgo: 0)
        guard case .sharePlate(let plate) = screen.presenter.mainAction else {
            Issue.record("A plate earned today is there to share")
            return
        }
        #expect(plate.id == "workouts-1")

        screen.interactor.auth = UserAuthInfo(uid: "me", isAnonymous: false)
        screen.interactor.workoutSessions = daily(3)
        #expect(screen.presenter.mainAction == nil)
    }

    @Test("The first workout starts from here")
    func startsFirstWorkout() async {
        let screen = makeScreen()
        own(screen)
        await screen.presenter.startWorkout()
        #expect(screen.interactor.startedCount == 1)
        #expect(screen.router.shown == ["tracker"])
    }

    @Test("A friend's workout of the last week can be cheered")
    func cheering() async {
        let screen = makeScreen()
        screen.interactor.remoteSessions = daily(2, author: "friend")
        await friend(screen)
        #expect(screen.presenter.cheer?.session.id == "friend-1")
        screen.presenter.cheer?.onLikeButtonPressed()
        #expect(await TestManagers.eventually { screen.interactor.likedIds == ["friend-1"] })

        let old = makeScreen()
        old.interactor.remoteSessions = daily(2, author: "friend", endingAgo: 9)
        await friend(old)
        #expect(old.presenter.cheer == nil)
    }

    // MARK: - What friends see

    @Test("As a friend sees it there is nothing kept private and nothing to change")
    func asFriend() {
        let screen = makeScreen()
        var kept = DashboardFixture.session(id: "kept", on: .now.addingTimeInterval(-60))
        kept.isKeptPrivate = true
        var hidden = DashboardFixture.session(id: "hidden", on: .now.addingTimeInterval(-120))
        hidden.hidden = true
        screen.interactor.workoutSessions = [kept, hidden, DashboardFixture.session(id: "shared", on: .now.addingTimeInterval(-180))]

        own(screen)
        #expect(screen.presenter.sessions.count == 3)
        screen.presenter.onWhatFriendsSeePressed()
        #expect(screen.router.profile?.isAsFriend == true)

        own(screen, isAsFriend: true)
        #expect(screen.presenter.sessions.map(\.id) == ["shared"])
        #expect(!screen.presenter.showsOwnThings)
        #expect(screen.presenter.mainAction == nil)
        #expect(screen.presenter.weeklyGoalText == nil)
    }

    @Test("Under the reader's name is how much they have done, and under a friend's their handle")
    func underName() async {
        let screen = makeScreen()
        screen.interactor.currentUser = UserModel(userId: "me")
        own(screen)
        #expect(screen.presenter.underName == "New here")
        #expect(screen.presenter.isNameless)
        screen.interactor.workoutSessions = [DashboardFixture.session(id: "a", on: .now.addingTimeInterval(-60))]
        #expect(screen.presenter.underName.hasPrefix("1 workout since "))

        let other = makeScreen()
        await friend(other)
        #expect(other.presenter.underName == "Follows you")
        #expect(!other.presenter.isNameless)
    }
}
