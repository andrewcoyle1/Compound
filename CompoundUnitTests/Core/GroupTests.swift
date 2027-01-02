//
//  GroupTests.swift
//  CompoundUnitTests
//

import Foundation
import Testing
import SwiftUI
@testable import Compound

/// A named group: its week, its page on Social, making one and being asked into one.
@MainActor
struct GroupTests {

    private static let now = DashboardFixture.date(day: 8)

    private func group(
        owner: String = "sam", members: [String] = ["sam", "rosa", "me"], asked: [String] = ["tom"]
    ) -> FriendGroup {
        FriendGroup(id: "g1", ownerId: owner, name: "Garage Crew", memberIds: members, invitedIds: asked)
    }

    private func user(_ id: String, following: [String] = [], isPrivate: Bool = false, goal: Int = 4) -> UserModel {
        UserModel(userId: id, submittedFirstName: id.capitalized, followingIds: following, isPrivate: isPrivate, weeklySessionGoal: goal)
    }

    private func week(_ hoursAgo: [Double], goal: Int) -> GroupWeek {
        GroupWeek(trainedAt: hoursAgo.map { Self.now.addingTimeInterval(-$0 * 3_600) }, goal: goal)
    }

    private func page(
        _ weeks: [String: GroupWeek], away: Set<String> = [], picked: String? = nil
    ) -> GroupPage {
        let users = Dictionary(uniqueKeysWithValues: ["sam", "rosa", "me", "tom"].map { ($0, user($0)) })
        return GroupPage.make(group: group(), weeks: weeks, users: users, readerId: "me", away: away, pickedId: picked, now: Self.now)
    }

    // MARK: The page

    @Test("The bar is everyone's goals, with a plate for each workout up to each goal")
    func bar() {
        let page = page(["sam": week([2, 3], goal: 4), "rosa": week([1, 2, 3], goal: 2), "me": week([5], goal: 3)])
        #expect(page.bar.total == 9)
        #expect(page.bar.plates.count == 5, "a workout over a goal fills nobody else's place")
        #expect(page.people.map(\.id) == ["sam", "rosa", "me", "tom"])
        #expect(page.people.map(\.week) == ["2 of 4", "3 of 2", "1 of 3", nil])
        #expect(page.people.last?.isWaiting == true)
    }

    @Test("Whoever trained last is picked, until the reader picks")
    func picked() {
        let weeks = ["sam": week([2], goal: 4), "rosa": week([1], goal: 4), "me": week([0.5], goal: 4)]
        #expect(page(weeks).picked?.person.id == "rosa")
        #expect(page(weeks, picked: "sam").picked?.person.id == "sam")
        #expect(page([:]).picked?.person.id == "me", "the reader when nobody has")
    }

    @Test("Last week's workouts, and someone on a break, are not on it")
    func leftOut() {
        let page = page(["sam": week([24 * 9], goal: 4), "rosa": week([1], goal: 4)], away: ["rosa"])
        #expect(page.bar.plates.isEmpty)
        #expect(page.bar.total == 8)
        #expect(page.people.first { $0.id == "rosa" }?.week == nil)
    }

    /// The others only ever learn when, and never of a workout kept private.
    @Test("The reader's own week leaves out a workout kept private")
    func ownWeek() {
        var hidden = DashboardFixture.session(id: "b", author: "me", on: Self.now.addingTimeInterval(-7_200))
        hidden.isKeptPrivate = true
        let sessions = [DashboardFixture.session(id: "a", author: "me", on: Self.now.addingTimeInterval(-3_600)), hidden]
        let week = GroupWeek.make(user: user("me", goal: 5), sessions: sessions, inWeekOf: Self.now)
        #expect(week == GroupWeek(trainedAt: [Self.now.addingTimeInterval(-3_600)], goal: 5))
    }

    // MARK: The manager

    @Test("Groups, invitations and weeks load, and the reader's week is shared")
    func refreshing() async throws {
        let service = MockGroupService(
            groups: [group(), FriendGroup(id: "g2", ownerId: "sam", name: "Early Birds", memberIds: ["sam"], invitedIds: ["me"])],
            weeks: ["g1": ["sam": week([2], goal: 4)]]
        )
        let manager = GroupManager(service: service)
        let mine = week([1], goal: 3)
        try await manager.refresh(userId: "me", week: mine)
        #expect(manager.groups.map(\.id) == ["g1"])
        #expect(manager.invitations.map(\.id) == ["g2"])
        #expect(service.weeks["g1"]?["me"] == mine)

        try await manager.join(manager.invitations[0], userId: "me", week: mine)
        #expect(manager.groups.map(\.id) == ["g2", "g1"], "by name")
        #expect(service.weeks["g2"]?["me"] == mine)

        try await manager.leave(manager.groups[1], userId: "me")
        #expect(manager.groups.map(\.id) == ["g2"])
        #expect(service.weeks["g1"]?["me"] == nil)
    }

    @Test("A group passes on when its owner leaves, and goes with its last member")
    func ownerLeaves() async throws {
        let service = MockGroupService(groups: [group(owner: "me", members: ["me", "sam"])], weeks: [:])
        let manager = GroupManager(service: service)
        try await manager.refresh(userId: "me", week: nil)
        try await manager.leave(manager.groups[0], userId: "me")
        #expect(service.groups.first?.ownerId == "sam")
        try await service.leaveGroup(service.groups[0], userId: "sam")
        #expect(service.groups.isEmpty)
    }

    @Test("Eight people at most, those asked among them")
    func room() {
        #expect(group().room == 4)
        #expect(group(members: (0..<8).map { "u\($0)" }, asked: ["u0", "x"]).room == 0)
    }

    // MARK: Making one

    private final class MakeInteractor: SpyGlobalInteractor, NewGroupInteractor, GroupInvitationInteractor {
        var currentUser: UserModel?
        var followingUsers: [UserModel] = []
        private(set) var made: [String] = []
        private(set) var askedMore: [String] = []
        private(set) var joined: [String] = []
        private(set) var declined: [String] = []
        func createGroup(name: String, askedIds: [String]) async throws -> FriendGroup {
            made.append("\(name): \(askedIds.joined(separator: ","))")
            return FriendGroup(id: "new", ownerId: "me", name: name, memberIds: ["me"], invitedIds: askedIds)
        }
        func ask(_ userIds: [String], into group: FriendGroup) async throws { askedMore += userIds }
        func joinGroup(_ group: FriendGroup) async throws { joined.append(group.id) }
        func declineInvitation(id: String) async throws { declined.append(id) }
        func getUser(userId: String) async throws -> UserModel { UserModel(userId: userId, submittedFirstName: "Rosa") }
    }

    private final class MakeRouter: NewGroupRouter, GroupInvitationRouter {
        let router: AnyRouter = TestRouting.anyRouter
        func showDevSettingsView() { }
    }

    private func maker(friends: Int) -> MakeInteractor {
        let interactor = MakeInteractor()
        interactor.currentUser = user("me")
        interactor.followingUsers = (0..<friends).map { user("f\($0)", following: ["me"]) } + [user("oneway")]
        return interactor
    }

    @Test("A new group needs a name that is fit to read, and somebody who follows back")
    func making() async {
        let interactor = maker(friends: 2)
        let presenter = NewGroupPresenter(interactor: interactor, router: MakeRouter(), delegate: NewGroupDelegate())
        #expect(presenter.candidates.map(\.userId) == ["f0", "f1"])
        presenter.onPicked(presenter.candidates[1])
        #expect(!presenter.canAsk, "no name yet")
        #expect(presenter.nameProblem == nil, "and nothing to put right either")
        presenter.name = String(repeating: "a", count: 31)
        #expect(presenter.nameProblem != nil)
        #expect(!presenter.canAsk)
        presenter.name = "  Garage Crew "
        #expect(presenter.canAsk)
        #expect(presenter.count == "1 of 7")

        presenter.onAskPressed()
        #expect(await TestManagers.eventually { interactor.made == ["Garage Crew: f1"] })
    }

    @Test("No more can be picked than there is room for")
    func makingStopsAtEight() {
        let presenter = NewGroupPresenter(interactor: maker(friends: 9), router: MakeRouter(), delegate: NewGroupDelegate())
        presenter.candidates.forEach(presenter.onPicked)
        #expect(presenter.pickedIds.count == 7)
    }

    @Test("Asking more leaves out everyone in it or asked already, and keeps its name")
    func askingMore() async {
        let interactor = maker(friends: 3)
        let presenter = NewGroupPresenter(
            interactor: interactor, router: MakeRouter(),
            delegate: NewGroupDelegate(group: group(owner: "me", members: ["me", "f0"], asked: ["f1"]))
        )
        #expect(presenter.candidates.map(\.userId) == ["f2"])
        presenter.onPicked(presenter.candidates[0])
        presenter.onAskPressed()
        #expect(await TestManagers.eventually { interactor.askedMore == ["f2"] })
        #expect(interactor.made.isEmpty)
    }

    // MARK: Being asked

    @Test("An invitation says who asks and who is in it, and what they will see")
    func invitation() async {
        let interactor = maker(friends: 0)
        interactor.currentUser = user("me", isPrivate: true)
        interactor.followingUsers = [user("sam", following: ["me"])]
        let presenter = GroupInvitationPresenter(
            interactor: interactor, router: MakeRouter(),
            delegate: GroupInvitationDelegate(group: group(members: ["rosa", "sam"], asked: ["me"]))
        )
        await presenter.load()
        #expect(presenter.title == "Sam asks you into Garage Crew")
        #expect(presenter.detail == "Sam and Rosa are in it.")
        #expect(presenter.seen.contains("can’t open your workouts"))

        presenter.onNotNowPressed()
        #expect(await TestManagers.eventually { interactor.declined == ["g1"] })
        #expect(interactor.joined.isEmpty)
    }

    @Test("Joining")
    func joining() async {
        let interactor = maker(friends: 0)
        let presenter = GroupInvitationPresenter(
            interactor: interactor, router: MakeRouter(), delegate: GroupInvitationDelegate(group: group(members: ["sam"], asked: ["me"]))
        )
        presenter.onJoinPressed()
        #expect(await TestManagers.eventually { interactor.joined == ["g1"] })
    }

    // MARK: On Social

    private func card(_ person: String, count: Int, goal: Int) -> GroupPage.Card {
        GroupPage.Card(
            person: BarPerson(id: person, name: person.capitalized, imageUrl: nil, hue: 1), lastTrained: nil, count: count, goal: goal
        )
    }

    @Test("The card leads with their week, and says why a workout stays closed")
    func cardWords() {
        let interactor = SocialFeedPresenterTests.Interactor()
        let presenter = SocialPresenter(interactor: interactor, router: SocialFeedPresenterTests.Router())
        let reader = interactor.currentUser?.userId ?? ""
        presenter.groupUsers = [
            "rosa": user("rosa", isPrivate: true), "ben": user("ben", following: [reader], isPrivate: true), "sam": user("sam")
        ]
        #expect(presenter.title(of: card("rosa", count: 4, goal: 5)) == "4th of 5 this week")
        #expect(presenter.title(of: card("rosa", count: 6, goal: 5)) == "6th this week")
        #expect(presenter.title(of: card("rosa", count: 0, goal: 5)) == "A quiet week so far")
        #expect(presenter.detail(of: card("rosa", count: 1, goal: 5)) == "You don’t follow each other, so the workout itself stays closed.")
        #expect(presenter.detail(of: card("ben", count: 1, goal: 5)) == "You don’t follow Ben, so the workout itself stays closed.")
        #expect(presenter.detail(of: card("sam", count: 1, goal: 5)) == "Tap to see Sam’s workouts.")
        #expect(presenter.followOffer(for: card("rosa", count: 1, goal: 5))?.title == "Ask to Follow")
        #expect(presenter.followOffer(for: card("sam", count: 1, goal: 5))?.title == "Follow")
    }

    @Test("Without a group the screen is called Social")
    func title() {
        let presenter = SocialPresenter(interactor: SocialFeedPresenterTests.Interactor(), router: SocialFeedPresenterTests.Router())
        #expect(presenter.pageTitle == "Social")
        #expect(presenter.groupPage() == nil)
    }

    @Test("A push about a group opens Social on it")
    func push() {
        #expect(DeepLink(pushUserInfo: ["type": "group_invited", "group_id": "g1"]) == .group(id: "g1"))
        #expect(DeepLink(pushUserInfo: ["type": "challenge_invited", "challenge_id": "c1"]) == .challenge(id: "c1"))
    }
}
