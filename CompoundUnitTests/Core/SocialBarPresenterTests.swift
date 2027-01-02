//
//  SocialBarPresenterTests.swift
//  CompoundUnitTests
//

import Foundation
import SwiftUI
import Testing
@testable import Compound

// MARK: - The bar

/// Workouts, never kilos, and nobody ranked: each person fills only their own share.
@MainActor
struct SharedBarTests {

    private let monday = DashboardFixture.date(day: 9)

    private func user(_ id: String, goal: Int) -> UserModel {
        UserModel(userId: id, submittedFirstName: id.capitalized, weeklySessionGoal: goal)
    }

    private func sessions(_ author: String, _ count: Int) -> [WorkoutSessionModel] {
        (0..<count).map { DashboardFixture.session(id: "\(author)\($0)", author: author, on: monday.addingTimeInterval(Double($0) * 3_600)) }
    }

    private func bar(_ users: [UserModel], _ sessions: [WorkoutSessionModel]) -> SharedBar {
        SharedBar.make(users: users, readerId: "me", sessions: sessions, inWeekOf: monday)
    }

    @Test("A workout kept private is on nobody's bar, and the card says what the bar holds without it")
    func keptPrivateIsOffTheBar() {
        var mine = sessions("me", 2)
        mine[1].isKeptPrivate = true
        let bar = bar([user("tom", goal: 3), user("me", goal: 2)], mine + sessions("tom", 1))
        #expect(bar.plates.map(\.id) == ["me0", "tom0"] || bar.plates.map(\.id) == ["tom0", "me0"])
        let card = FriendsBar(bar: bar, session: mine[1], friends: [user("tom", goal: 3)])
        #expect(card.isKeptPrivate)
        #expect(card.detail.contains("2 of 5"))
    }

    @Test("As a workout ends, the card names who still has some to go, and says when the plate filled it")
    func finishedWorkoutOnTheBar() {
        let people = [user("maya", goal: 2), user("tom", goal: 3), user("me", goal: 2)]
        let mine = sessions("me", 2)
        let open = FriendsBar(bar: bar(people, mine + sessions("maya", 1)), session: mine[1], friends: Array(people.prefix(2)))
        #expect(open.title == "Your plate is on: 3 of 7")
        #expect(open.detail == "Maya needs 1 more, Tom 3")
        let full = FriendsBar(bar: bar(people, mine + sessions("maya", 2) + sessions("tom", 3)), session: mine[1], friends: Array(people.prefix(2)))
        #expect(full.title == "Your plate filled it: 7 of 7")
        // A third of two puts nothing on.
        let extra = sessions("me", 3)
        let over = FriendsBar(bar: bar(people, extra), session: extra[2], friends: Array(people.prefix(2)))
        #expect(over.title == "The bar is at 2 of 7")
    }

    @Test("Someone on a break is off the bar with their goal, and keeps their color")
    func awayIsOffTheBar() {
        let people = [user("maya", goal: 2), user("tom", goal: 3), user("me", goal: 2)]
        let all = sessions("maya", 1) + sessions("tom", 2) + sessions("me", 1)
        let whole = bar(people, all)
        let without = SharedBar.make(users: people, readerId: "me", sessions: all, away: ["tom"], inWeekOf: monday)
        #expect(without.total == 4)
        #expect(without.plates.count == 2)
        #expect(without.hue(of: "tom") == whole.hue(of: "tom"))
        #expect(without.hue(of: "maya") == whole.hue(of: "maya"))
        // Nobody is singled out beside the total.
        #expect(CircleWords.company(without) == "this week")
        let mine = SharedBar.make(users: people, readerId: "me", sessions: all, away: ["me"], inWeekOf: monday)
        #expect(CircleWords.company(mine) == "this week, without you")
    }

    @Test("Going past your own goal doesn't fill the bar for someone else")
    func extraWorkoutsDoNotCount() {
        let bar = bar([user("me", goal: 2), user("tom", goal: 3)], sessions("me", 6))
        #expect(bar.total == 5)
        #expect(bar.plates.count == 2)
        #expect(bar.missing == 3)
        #expect(!bar.isFull)
    }

    @Test("It is full once everyone has met their own goal")
    func fullWhenEveryoneIsDone() {
        let bar = bar([user("me", goal: 1), user("tom", goal: 2)], sessions("me", 1) + sessions("tom", 2))
        #expect(bar.isFull)
        #expect(bar.missing == 0)
    }

    @Test("The plates go on in the order they were earned")
    func platesInOrder() {
        let bar = bar([user("tom", goal: 3), user("me", goal: 3)], sessions("me", 2) + sessions("tom", 1))
        #expect(bar.plates.first?.id != "me1")
        #expect(bar.plates.last?.id == "me1")
        #expect(bar.plates.filter { $0.personId == "me" }.allSatisfy { $0.hue == nil })
    }

    @Test("No two friends on one bar share a color, and it stays theirs")
    func colorsAreDistinct() {
        let ids = (0..<7).map { "friend-\($0)" }
        let hues = SharedBar.hues(for: ids)
        #expect(Set(hues.values).count == 7)
        #expect(SharedBar.hues(for: ids.reversed()) == hues)
    }

    @Test("With too many friends, the ones who trained last are on it")
    func closestTrainedLast() {
        let friends = ["a", "b", "c"].map { user($0, goal: 3) }
        let kept = SharedBar.closest(friends, sessions: sessions("c", 1) + sessions("a", 2), most: 2)
        #expect(kept.map(\.userId) == ["a", "c"])
    }
}

// MARK: - The card under it

/// Which card shows, and that a workout nobody should see never does.
@MainActor
struct SocialBarPresenterTests {

    private typealias Interactor = SocialFeedPresenterTests.Interactor
    private typealias Router = SocialFeedPresenterTests.Router

    private struct Screen {
        let presenter: SocialPresenter
        let interactor: Interactor
        let router: Router

        @MainActor var stage: String? {
            switch presenter.page()?.stage {
            case .workout(let member, let card): "\(member.id):\(card.session.id)"
            case .quiet(let member, _): "quiet:\(member.id)"
            case .away(let member, _): "away:\(member.id)"
            case .full: "full"
            case .newWeek: "newWeek"
            case .alone: "alone"
            case nil: nil
            }
        }
    }

    private func makeScreen(following: [String] = ["amy"]) -> Screen {
        let interactor = Interactor()
        interactor.currentUser = UserModel(userId: "me", submittedFirstName: "Me", weeklySessionGoal: 1)
        interactor.followingUsers = following.map {
            UserModel(userId: $0, submittedFirstName: $0.capitalized, followingIds: ["me"], weeklySessionGoal: 1)
        }
        let router = Router()
        return Screen(presenter: SocialPresenter(interactor: interactor, router: router), interactor: interactor, router: router)
    }

    private var today: Date { Calendar.current.startOfDay(for: .now) }

    private func theirs(_ id: String, by author: String = "amy", after seconds: TimeInterval = 0, finished: Bool = true, isRestDay: Bool = false) -> WorkoutSessionModel {
        DashboardFixture.session(id: id, author: author, on: today.addingTimeInterval(seconds), finished: finished, isRestDay: isRestDay)
    }

    @Test("Following nobody, it asks for someone to load it with")
    func alone() {
        #expect(makeScreen(following: []).stage == "alone")
        #expect(makeScreen(following: []).presenter.page()?.isAlone == true)
        #expect(makeScreen().presenter.page()?.isAlone == false)
    }

    /// Someone followed who doesn't follow back hasn't agreed to be on a bar.
    @Test("Only people who follow back are on the bar, and everyone followed stays in Your People")
    func onlyMutuals() {
        let screen = makeScreen(following: ["amy"])
        screen.interactor.followingUsers.append(UserModel(userId: "bob", submittedFirstName: "Bob", weeklySessionGoal: 1))
        screen.interactor.followingWorkoutSessions = [theirs("b", by: "bob")]

        #expect(screen.presenter.page()?.members.map(\.id) == ["amy", "me"])
        #expect(screen.stage == "newWeek")
        #expect(screen.presenter.peopleWhoFollowBack == 1)
        #expect(Set(screen.presenter.friends.map(\.id)) == ["amy", "bob"])
        #expect(!screen.presenter.waitsForFollowBack)
    }

    @Test("With nobody following back yet, it says so and asks for someone to load it with")
    func nobodyFollowsBack() {
        let screen = makeScreen(following: [])
        #expect(!screen.presenter.waitsForFollowBack)
        screen.interactor.followingUsers = [UserModel(userId: "bob", submittedFirstName: "Bob")]
        #expect(screen.stage == "alone")
        #expect(screen.presenter.waitsForFollowBack)
    }

    @Test("With nothing on the bar it is a new week")
    func newWeek() {
        #expect(makeScreen().stage == "newWeek")
    }

    @Test("The friend who trained last is on the card")
    func latestFriend() {
        let screen = makeScreen(following: ["amy", "bob", "cal"])
        screen.interactor.followingWorkoutSessions = [theirs("a"), theirs("b", by: "bob", after: 60)]
        #expect(screen.stage == "bob:b")
    }

    @Test("Everyone done, the bar is full, and a face still opens its card")
    func full() {
        let screen = makeScreen()
        screen.interactor.workoutSessions = [DashboardFixture.session(id: "mine", on: today)]
        screen.interactor.followingWorkoutSessions = [theirs("a")]
        #expect(screen.stage == "full")

        screen.presenter.pickedPersonId = "amy"
        #expect(screen.stage == "amy:a")
    }

    @Test("A friend on a break is off the bar, can't be nudged, and their face says until when")
    func friendAway() throws {
        let screen = makeScreen(following: ["amy", "bob"])
        screen.interactor.friendsAway = ["bob": today.addingTimeInterval(864_000)]
        screen.interactor.followingWorkoutSessions = [theirs("a"), theirs("b", by: "bob", after: 60)]
        let page = try #require(screen.presenter.page())
        #expect(page.bar.people.map(\.id) == ["amy", "me"])
        #expect(page.members.map(\.id).contains("bob"))
        // The friend who trained last, of those who aren't away.
        #expect(screen.stage == "amy:a")

        screen.presenter.pickedPersonId = "bob"
        #expect(screen.stage == "away:bob")
        let bob = try #require(screen.presenter.circleMembers.first { $0.id == "bob" })
        #expect(!bob.canNudge)
        #expect(screen.presenter.lastCard(of: bob)?.session.id == "b")
    }

    @Test("On a break yourself, that is the first thing shown, and it ends with one tap")
    func readerAway() async throws {
        let screen = makeScreen()
        screen.interactor.breakUntil = today.addingTimeInterval(864_000)
        screen.interactor.followingWorkoutSessions = [theirs("a")]
        screen.interactor.workoutSessions = [DashboardFixture.session(id: "mine", on: today)]
        #expect(screen.stage == "away:me")
        #expect(screen.presenter.page()?.bar.people.map(\.id) == ["amy"])
        #expect(!screen.presenter.offersBreak)

        screen.presenter.onBackPressed()
        #expect(await TestManagers.eventually { screen.interactor.breakUntil == nil })
        #expect(screen.stage == "full")
        #expect(screen.presenter.offersBreak)
    }

    /// A workout still being logged and a rest day a plan made ahead are nobody else's business.
    @Test("An unfinished workout or a rest day is never on the card")
    func nothingUnfinished() {
        let screen = makeScreen()
        screen.interactor.followingWorkoutSessions = [theirs("open", finished: false), theirs("rest", isRestDay: true)]
        #expect(screen.stage == "newWeek")
        screen.presenter.pickedPersonId = "amy"
        #expect(screen.stage == "quiet:amy")
    }

    /// Blocking unfollows, but the sync can still hold their workouts until it next emits.
    @Test("Someone blocked is neither on the bar nor on the card")
    func blocked() {
        let screen = makeScreen(following: ["amy", "bob"])
        screen.interactor.currentUser = UserModel(userId: "me", blockedUserIds: ["bob"], weeklySessionGoal: 3)
        screen.interactor.followingWorkoutSessions = [theirs("a"), theirs("b", by: "bob", after: 60)]
        #expect(screen.stage == "amy:a")
        #expect(screen.presenter.page()?.bar.people.contains { $0.id == "bob" } == false)
    }

    /// The bar is worked out again at every redraw, and a cheer on its way must not go out with it.
    @Test("A cheer stays on the card through a redraw")
    func cheerIsKept() async throws {
        let screen = makeScreen(following: ["amy", "bob"])
        screen.interactor.followingWorkoutSessions = [theirs("a")]
        guard case .workout(_, let card) = screen.presenter.page()?.stage else { Issue.record("no workout on the card"); return }

        card.onLikeButtonPressed()

        guard case .workout(_, let again) = screen.presenter.page()?.stage else { Issue.record("no workout on the card"); return }
        #expect(again === card)
        #expect(again.isLiked)
        #expect(await TestManagers.eventually { screen.interactor.likedSessionIds == ["a"] })
    }

    @Test("A second tap on a face opens the person")
    func secondTapOpensThem() throws {
        let screen = makeScreen()
        let amy = try #require(screen.presenter.circleMembers.first { $0.id == "amy" })

        screen.presenter.onFacePressed(amy)
        #expect(screen.presenter.pickedPersonId == "amy")
        #expect(screen.router.shown.isEmpty)

        screen.presenter.onFacePressed(amy)
        #expect(screen.router.shown == ["socialProfile:amy"])
    }

    @Test("Cheering everyone leaves out those already cheered")
    func cheerEveryone() async {
        let screen = makeScreen(following: ["amy", "bob"])
        var cheered = theirs("b", by: "bob")
        cheered.likedByUserIds = ["me"]
        screen.interactor.followingWorkoutSessions = [theirs("a"), cheered]

        let left = screen.presenter.uncheeredToday()
        #expect(left.map(\.session.id) == ["a"])
        screen.presenter.onCheerEveryonePressed(left)
        #expect(await TestManagers.eventually { screen.interactor.likedSessionIds == ["a"] })
    }
}

// MARK: - In words

struct CircleWordsTests {

    @Test("A workout's place in the week")
    func ordinals() {
        #expect(CircleWords.ordinal(3) == "3rd")
        #expect(CircleWords.ordinal(5) == "5th")
    }

    @Test("Who cheered: names first, then you, then how many more")
    func cheers() {
        #expect(CircleWords.cheers([], isCheered: false, others: 0) == "No cheers yet")
        #expect(CircleWords.cheers([], isCheered: true, others: 0) == "You")
        #expect(CircleWords.cheers(["Priya", "Tom"], isCheered: false, others: 0) == "Priya and Tom")
        #expect(CircleWords.cheers(["Priya"], isCheered: true, others: 2) == "Priya, you, and 2 more")
    }

    @Test("Older than a week, a day is a date")
    func day() {
        let now = DashboardDates.date(day: 20)
        #expect(CircleWords.day(DashboardDates.date(day: 17), now: now) == DashboardDates.date(day: 17).formatted(.dateTime.weekday(.wide)))
        #expect(CircleWords.day(DashboardDates.date(day: 3), now: now) == DashboardDates.date(day: 3).formatted(.dateTime.month(.wide).day()))
    }

    private enum DashboardDates {
        static func date(day: Int) -> Date {
            Calendar.current.date(from: DateComponents(year: 2026, month: 3, day: day, hour: 9)) ?? .distantPast
        }
    }
}
