//
//  FriendsChoicesTests.swift
//  CompoundUnitTests
//

import Foundation
import SwiftUI
import Testing
@testable import Compound

/// Who is on the bar, and hearing less from someone without telling them.
@MainActor
struct FriendsChoicesTests {

    private typealias ProfileInteractorDouble = SocialProfilePresenterTests.Interactor
    private typealias ProfileRouterDouble = SocialProfilePresenterTests.Router

    private func friends(_ ids: [String]) -> [UserModel] {
        ids.map { UserModel(userId: $0, submittedFirstName: $0.capitalized, followingIds: ["me"], weeklySessionGoal: 1) }
    }

    // MARK: - The bar

    @Test("Only the ones chosen are on the bar")
    func chosen() {
        let settings = PrivateUserSettings(barUserIds: ["cal", "amy"])
        let onBar = SharedBar.friends(from: friends(["amy", "bob", "cal"]), settings: settings, sessions: [])
        #expect(onBar.map(\.userId) == ["amy", "cal"])
    }

    @Test("With nobody chosen, or nobody chosen still followed, everyone is")
    func notChosen() {
        let everyone = friends(["amy", "bob"])
        for ids in [nil, [], ["gone"]] as [[String]?] {
            #expect(SharedBar.friends(from: everyone, settings: PrivateUserSettings(barUserIds: ids), sessions: []).count == 2)
        }
    }

    @Test("Someone muted is off the bar, chosen or not")
    func mutedOffBar() {
        let settings = PrivateUserSettings(mutedUserIds: ["amy"], barUserIds: ["amy", "bob"])
        #expect(SharedBar.friends(from: friends(["amy", "bob"]), settings: settings, sessions: []).map(\.userId) == ["bob"])
    }

    @Test("The page keeps who was picked, and going back to who trained last writes an empty list")
    func picking() async {
        let interactor = BarInteractor()
        interactor.followingUsers = friends(["amy", "bob"]) + [UserModel(userId: "cal")]
        let presenter = BarPeoplePresenter(interactor: interactor, router: BarRouter())
        #expect(presenter.picked == ["amy", "bob"])
        // Cal doesn't follow back.
        #expect(presenter.friends.map(\.userId) == ["amy", "bob"])

        presenter.onPicked(interactor.followingUsers[0])
        await presenter.onSavePressed()
        #expect(interactor.privateUserSettings.barUserIds == ["bob"])
        #expect(presenter.hasChosen)

        await presenter.onWhoeverTrainedPressed()
        #expect(interactor.privateUserSettings.barUserIds == [])
        #expect(!presenter.hasChosen)
    }

    @Test("A full bar takes nobody more until someone comes off")
    func full() {
        let interactor = BarInteractor()
        interactor.followingUsers = friends(["a1", "a2", "a3", "a4", "a5", "a6", "a7", "a8"])
        let presenter = BarPeoplePresenter(interactor: interactor, router: BarRouter())
        #expect(presenter.isFull)
        let off = interactor.followingUsers.filter { !presenter.isPicked($0) }
        #expect(off.count == 1)

        presenter.onPicked(off[0])
        #expect(!presenter.isPicked(off[0]))

        let kept = interactor.followingUsers.first { presenter.isPicked($0) }
        if let kept { presenter.onPicked(kept) }
        presenter.onPicked(off[0])
        #expect(presenter.isPicked(off[0]))
        #expect(presenter.isFull)
    }

    // MARK: - Mute

    private func profile(following: [String] = ["amy"], user: UserModel? = nil, asFriend: Bool = false) -> ProfileScreen {
        let interactor = ProfileInteractorDouble()
        interactor.currentUser = UserModel(userId: "me", submittedFirstName: "Me", followingIds: following)
        let router = ProfileRouterDouble()
        let presenter = SocialProfilePresenter(interactor: interactor, router: router)
        presenter.onViewAppear(delegate: SocialProfileDelegate(user: user ?? friends(["amy"])[0], isAsFriend: asFriend))
        return ProfileScreen(presenter: presenter, interactor: interactor, router: router)
    }

    private struct ProfileScreen {
        let presenter: SocialProfilePresenter
        let interactor: ProfileInteractorDouble
        let router: ProfileRouterDouble
    }

    @Test("Muting is kept, and can be taken back")
    func mute() async {
        let screen = profile()
        #expect(screen.presenter.moreChoices == [.mute, .unfollow, .remove, .report, .block])

        screen.presenter.onMorePicked(.mute)
        #expect(await TestManagers.eventually { screen.presenter.isMuted })
        #expect(screen.interactor.privateUserSettings.mutedUserIds == ["amy"])
        #expect(screen.presenter.moreChoices.first == .unmute)
        #expect(screen.presenter.isFollowing)

        screen.presenter.onMorePicked(.unmute)
        #expect(await TestManagers.eventually { !screen.presenter.isMuted })
        #expect(screen.interactor.privateUserSettings.mutedUserIds == [])
    }

    @Test("Someone blocked can only be unblocked or reported, and a stranger has nothing to mute")
    func choices() {
        let screen = profile(following: [])
        #expect(screen.presenter.moreChoices == [.remove, .report, .block])
        screen.interactor.currentUser = UserModel(userId: "me", blockedUserIds: ["amy"])
        #expect(screen.presenter.moreChoices == [.unblock, .report])
    }

    @Test("Removing a follower stops it saying they follow you")
    func remove() async {
        let screen = profile()
        #expect(screen.presenter.followsYou)
        await screen.presenter.removeFollower()
        #expect(screen.interactor.removedIds == ["amy"])
        #expect(!screen.presenter.followsYou)
    }

    // MARK: - As a friend sees it

    @Test("Your own profile as a friend sees it has none of your own buttons, and leaves out a hidden workout")
    func asFriend() {
        let reader = UserModel(userId: "me", submittedFirstName: "Me")
        var hidden = DashboardFixture.session(id: "hidden", on: DashboardFixture.date(day: 9))
        hidden.hidden = true
        let shown = DashboardFixture.session(id: "shown", on: DashboardFixture.date(day: 10))

        let own = profile(user: reader)
        own.interactor.workoutSessions = [hidden, shown]
        #expect(own.presenter.showsOwnThings)
        #expect(own.presenter.sessions.count == 2)

        let friend = profile(user: reader, asFriend: true)
        friend.interactor.workoutSessions = [hidden, shown]
        #expect(!friend.presenter.showsOwnThings)
        #expect(friend.presenter.weeklyGoalText == nil)
        #expect(friend.presenter.sessions.map(\.id) == ["shown"])
        #expect(!friend.presenter.showsFollowButton)
    }
}

@MainActor
private final class BarInteractor: SpyGlobalInteractor, BarPeopleInteractor {
    var currentUser: UserModel? = UserModel(userId: "me")
    var followingUsers: [UserModel] = []
    var workoutSessions: [WorkoutSessionModel] = []
    var followingWorkoutSessions: [WorkoutSessionModel] = []
    var privateUserSettings = PrivateUserSettings()
    func updatePrivateUserSettings(_ change: (inout PrivateUserSettings) -> Void) async throws { change(&privateUserSettings) }
}

private final class BarRouter: SpyScreenRouter, BarPeopleRouter { }
