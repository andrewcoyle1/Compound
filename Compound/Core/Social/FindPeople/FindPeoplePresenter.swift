//
//  FindPeoplePresenter.swift
//  Compound
//

import SwiftUI

@MainActor
protocol FindPeopleInteractor: FollowInteractor {
    var followingUsers: [UserModel] { get }
    func fetchUsers(userIds: [String]) async throws -> [UserModel]
    func searchUsers(query: String) async throws -> [UserModel]
}

extension CoreInteractor: FindPeopleInteractor {
    func searchUsers(query: String) async throws -> [UserModel] {
        let results = try await userManager.searchUsersByNameOrHandle(query: query)
        // Private profiles are found like any other; following one sends a request.
        return results.filter { $0.userId != currentUser?.userId }
    }
}

@MainActor
protocol FindPeopleRouter: GlobalRouter {
    func showSocialProfileView(delegate: SocialProfileDelegate)
    func showInviteFriendView()
    func showInviteCodeView()
}

extension CoreRouter: FindPeopleRouter { }

/// Finding someone by name or username, with people your friends already follow under the field.
@Observable
@MainActor
final class FindPeoplePresenter {
    private let interactor: FindPeopleInteractor
    private let router: FindPeopleRouter
    private let followFlow: FollowFlow

    var search: PeopleSearch
    private var friendsOfFriends: [UserModel] = []

    private static let mostSuggested = 10

    init(interactor: FindPeopleInteractor, router: FindPeopleRouter) {
        self.interactor = interactor
        self.router = router
        self.followFlow = FollowFlow(interactor: interactor, router: router)
        self.search = PeopleSearch(
            followingUsers: { [interactor] in
                let reader = interactor.currentUser
                return interactor.followingUsers.filter { !(reader?.hasBlocked($0.userId) ?? false) }
            },
            searchUsers: { [interactor] query in try await interactor.searchUsers(query: query) }
        )
    }

    /// Only people a friend follows, never a stranger, and those the most friends follow first. Someone followed
    /// from here drops out.
    var suggestions: [UserModel] {
        let reader = interactor.currentUser
        return friendsOfFriends
            .filter { $0.isPrivate != true && reader?.follows($0.userId) != true && reader?.hasBlocked($0.userId) != true }
            .map { (user: $0, friends: friendsFollowing($0).count) }
            .filter { $0.friends > 0 }
            .sorted { ($1.friends, $0.user.userId) < ($0.friends, $1.user.userId) }
            .prefix(Self.mostSuggested)
            .map(\.user)
    }

    /// The ids the most friends follow, as many as one read takes: private profiles among them are left out after it.
    private var candidateIds: [String] {
        guard let reader = interactor.currentUser else { return [] }
        var counts: [String: Int] = [:]
        for id in interactor.followingUsers.flatMap({ Set($0.followingIds ?? []) }) { counts[id, default: 0] += 1 }
        return counts
            .filter { $0.key != reader.userId && !reader.follows($0.key) && !reader.hasBlocked($0.key) }
            .sorted { ($1.value, $0.key) < ($0.value, $1.key) }
            .prefix(30)
            .map(\.key)
    }

    private func friendsFollowing(_ user: UserModel) -> [UserModel] {
        interactor.followingUsers.filter { $0.userId != user.userId && $0.follows(user.userId) }
    }

    /// "Maya follows them", "2 friends in common", or the username.
    func detail(for user: UserModel) -> String {
        let friends = friendsFollowing(user)
        if friends.count == 1, let name = friends[0].firstNameCalculated { return String(localized: "\(name) follows them") }
        if friends.count > 1 { return String(localized: "\(friends.count) friends in common") }
        return user.username.map { "@\($0)" } ?? String(localized: "New here")
    }

    func followState(for user: UserModel) -> FollowState {
        followFlow.state(for: user)
    }

    func onAppear() {
        interactor.trackScreenEvent(event: AnyLoggableEvent(eventName: "FindPeopleView_Appear"))
    }

    func loadSuggestions() async {
        // Silent: suggestions are an extra; none is the right fallback.
        let ids = candidateIds
        guard !ids.isEmpty else { return }
        do {
            friendsOfFriends = try await interactor.fetchUsers(userIds: ids)
        } catch {
            interactor.trackEvent(eventName: "FindPeopleView_Suggestions_Fail", parameters: error.eventParameters, type: .warning)
            friendsOfFriends = []
        }
    }

    func onFollowPressed(_ user: UserModel) {
        interactor.trackEvent(eventName: "FindPeopleView_Follow_Press", parameters: nil, type: .analytic)
        followFlow.onButtonPressed(user: user)
    }

    func onPersonPressed(_ user: UserModel) {
        router.showSocialProfileView(delegate: SocialProfileDelegate(user: user))
    }

    func onInvitePressed() { router.showInviteFriendView() }
    func onCodePressed() { router.showInviteCodeView() }
}
