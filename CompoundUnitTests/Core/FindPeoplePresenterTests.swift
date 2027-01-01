//
//  FindPeoplePresenterTests.swift
//  CompoundUnitTests
//

import Foundation
import SwiftUI
import Testing
@testable import Compound

/// Finding someone, by name or among the people your friends follow.
@MainActor
struct FindPeoplePresenterTests {

    private final class Interactor: SpyGlobalInteractor, FindPeopleInteractor {
        var currentUser: UserModel? = UserModel(userId: "me")
        var followingUsers: [UserModel] = []
        var suggested: [UserModel] = []
        var sentFollowRequestIds: Set<String> = []
        private(set) var followed: [String] = []
        func fetchSuggestedUsers() async throws -> [UserModel] { suggested }
        func searchUsers(query: String) async throws -> [UserModel] { [] }
        func followUser(userId: String) async throws { followed.append(userId) }
        func unfollowUser(userId: String) async throws { }
        func sendFollowRequest(to user: UserModel) async throws { sentFollowRequestIds.insert(user.userId) }
        func cancelFollowRequest(userId: String) async throws { sentFollowRequestIds.remove(userId) }
    }

    private final class Router: FindPeopleRouter {
        let router: AnyRouter = TestRouting.anyRouter
        private(set) var shown: [String] = []
        func showDevSettingsView() { }
        func showSocialProfileView(delegate: SocialProfileDelegate) { shown.append(delegate.user.userId) }
        func showInviteFriendView() { shown.append("invite") }
        func showInviteCodeView() { shown.append("code") }
        func showAlert(title: String, subtitle: String?, buttons: (@Sendable () -> AnyView)?) { }
        func showSimpleAlert(title: String, subtitle: String?) { }
    }

    private let interactor = Interactor()
    private let router = Router()

    private func makePresenter() -> FindPeoplePresenter { FindPeoplePresenter(interactor: interactor, router: router) }

    @Test("Those with the most friends in common come first, and say so")
    func mostInCommonFirst() async {
        interactor.followingUsers = [
            UserModel(userId: "amy", submittedFirstName: "Amy", followingIds: ["both", "one"]),
            UserModel(userId: "bob", submittedFirstName: "Bob", followingIds: ["both"])
        ]
        interactor.suggested = ["none", "one", "both"].map { UserModel(userId: $0) }
        let presenter = makePresenter()
        await presenter.loadSuggestions()

        #expect(presenter.suggestions.map(\.userId) == ["both", "one", "none"])
        #expect(presenter.suggestions.map { presenter.detail(for: $0) } == ["2 friends in common", "Amy follows them", "New here"])
        #expect(presenter.hasCommonFriends)
    }

    @Test("Someone followed or blocked is no longer suggested")
    func followedAndBlockedDropOut() async {
        interactor.suggested = ["a", "b", "c"].map { UserModel(userId: $0) }
        let presenter = makePresenter()
        await presenter.loadSuggestions()

        presenter.onFollowPressed(UserModel(userId: "a"))
        #expect(await TestManagers.eventually { interactor.followed == ["a"] })
        interactor.currentUser = UserModel(userId: "me", blockedUserIds: ["b"], followingIds: ["a"])

        #expect(presenter.suggestions.map(\.userId) == ["c"])
    }

    @Test("Search finds a friend by a misspelt name, a full name or a handle", arguments: ["jonatan", "jonathan reed", "@jreed"])
    func searchForgivesTypos(query: String) {
        interactor.followingUsers = [
            UserModel(userId: "jon", submittedFirstName: "Jonathan", submittedLastName: "Reed").withUsername("jreed"),
            UserModel(userId: "amy", submittedFirstName: "Amy")
        ]
        let presenter = makePresenter()
        presenter.search.query = query
        #expect(presenter.search.results.map(\.userId) == ["jon"])
    }

    @Test("Search leaves out blocked accounts")
    func searchLeavesOutBlocked() {
        interactor.currentUser = UserModel(userId: "me", blockedUserIds: ["blocked"])
        interactor.followingUsers = [
            UserModel(userId: "friend", submittedFirstName: "Ben"),
            UserModel(userId: "blocked", submittedFirstName: "Benny")
        ]
        let presenter = makePresenter()
        presenter.search.query = "ben"
        #expect(presenter.search.results.map(\.userId) == ["friend"])
    }
}

/// Typing a friend's code.
@MainActor
struct InviteCodePresenterTests {

    private let interactor = InviteAcceptFlowTests.Interactor()
    private let router = InviteAcceptFlowTests.Router()

    private func makePresenter() -> InviteCodePresenter { InviteCodePresenter(interactor: interactor, router: router) }

    @Test("Spaces, dashes, small letters and a whole link all come down to the code", arguments: [
        "push2345", "PUSH-2345", " push 2345 ", "compound://join/PUSH2345", "PUSH23456789"
    ])
    func codeIsCleaned(typed: String) {
        let presenter = makePresenter()
        presenter.code = typed
        #expect(presenter.code == "PUSH2345")
        #expect(presenter.canJoin)
    }

    @Test("A code that is too short can't be sent")
    func shortCode() async {
        let presenter = makePresenter()
        presenter.code = "PUSH"
        await presenter.onJoinPressed()
        #expect(interactor.codes.isEmpty)
    }

    @Test("A friend's code opens their page")
    func joins() async {
        interactor.result = .success((
            UserModel(userId: "alex", firstName: "Alex"), InviteAcceptance(inviterId: "alex", youFollow: .following, theyFollow: .following)
        ))
        let presenter = makePresenter()
        presenter.code = "PUSH2345"
        await presenter.onJoinPressed()
        #expect(interactor.codes == ["PUSH2345"])
        #expect(router.profileUserIds == ["alex"])
        #expect(presenter.problem == nil)
    }

    @Test("A code nobody has is said beside the letters, until they change")
    func unknownCode() async {
        let presenter = makePresenter()
        presenter.code = "PUSH2345"
        await presenter.onJoinPressed()
        #expect(presenter.problem?.title == "No one has this code")
        #expect(router.alerts.isEmpty)

        presenter.code = "PUSH234"
        #expect(presenter.problem == nil)
    }
}
