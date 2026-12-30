//
//  FindPeoplePresenter.swift
//  Compound
//

import SwiftUI

@MainActor
protocol FindPeopleInteractor: FollowInteractor {
    var followingUsers: [UserModel] { get }
    func fetchSuggestedUsers() async throws -> [UserModel]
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
    private(set) var suggestedUsers: [UserModel] = []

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

    /// Those with the most friends in common first. A person followed from here drops out.
    var suggestions: [UserModel] {
        let reader = interactor.currentUser
        let following = Set(reader?.followingIds ?? [])
        return suggestedUsers
            .filter { !following.contains($0.userId) && !(reader?.hasBlocked($0.userId) ?? false) }
            .enumerated()
            .sorted { lhs, rhs in
                let left = friendsFollowing(lhs.element).count, right = friendsFollowing(rhs.element).count
                return left == right ? lhs.offset < rhs.offset : left > right
            }
            .map(\.element)
    }

    /// Whether any of them trains with someone the reader knows, which is what the heading says.
    var hasCommonFriends: Bool { suggestions.contains { !friendsFollowing($0).isEmpty } }

    private func friendsFollowing(_ user: UserModel) -> [UserModel] {
        interactor.followingUsers.filter { $0.userId != user.userId && $0.followingIds?.contains(user.userId) == true }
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
        do {
            suggestedUsers = try await interactor.fetchSuggestedUsers()
        } catch {
            interactor.trackEvent(eventName: "FindPeopleView_Suggestions_Fail", parameters: error.eventParameters, type: .warning)
            suggestedUsers = []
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
