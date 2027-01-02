//
//  SocialProfilePresenterTests.swift
//  CompoundUnitTests
//
//  Created by Andrew Coyle on 21/09/2026.
//

import Testing
import Foundation
import SwiftUI
@testable import Compound

// MARK: - Social profile

/// Someone else's profile, reached from a feed row.
///
/// Nobody is counted here, and only the reader's own page opens lists of people.
@MainActor
struct SocialProfilePresenterTests {

    final class Interactor: SpyGlobalInteractor, SocialProfileInteractor {
        var currentUser: UserModel? = DashboardFixture.user("me")
        var privateUserSettings = PrivateUserSettings()
        private(set) var removedIds: [String] = []
        func removeFollower(userId: String) async throws { removedIds.append(userId) }
        func updatePrivateUserSettings(_ change: (inout PrivateUserSettings) -> Void) async throws { change(&privateUserSettings) }
        var followingUsers: [UserModel] = []
        var followers: [UserModel] = []
        var fetchError: Error?
        var followError: Error?
        var workoutSessions: [WorkoutSessionModel] = []
        var activeMesocycle: Mesocycle?
        var allExercises: [ExerciseModel] = []
        var allWorkoutTemplates: [WorkoutTemplateModel] = []
        var remoteSessions: [WorkoutSessionModel] = []
        private(set) var fetchedFollowerIds: [String] = []
        private(set) var fetchedSessionAuthorIds: [String] = []

        func myInvite() async throws -> InviteModel {
            InviteModel(code: "PUSH2345", inviterId: "me")
        }

        private(set) var fetchedSince: Date?
        var sessionsError: Error?
        func fetchWorkoutSessions(authorId: String, since: Date) async throws -> [WorkoutSessionModel] {
            fetchedSessionAuthorIds.append(authorId)
            fetchedSince = since
            if let sessionsError { throw sessionsError }
            return remoteSessions
        }

        var auth: UserAuthInfo? = UserAuthInfo(uid: "me")
        var weeklyStreak = WeeklyStreak.fixture(weeks: 0)
        var trainingBreaks: [TrainingBreak] = []
        var breakUntil: Date?
        var friendsAway: [String: Date] = [:]
        func friendAwayUntil(_ userId: String) -> Date? { friendsAway[userId] }

        var activeSession: WorkoutSessionModel?
        private(set) var startedCount = 0
        func startBlankWorkout() async throws { startedCount += 1 }
        func deleteActiveSession() throws { activeSession = nil }

        var localSessions: [WorkoutSessionModel] = []
        func workoutSessions(authoredBy authorId: String) -> [WorkoutSessionModel] { localSessions.filter { $0.authorId == authorId } }
        private(set) var likedIds: [String] = []
        func likeSession(sessionId: String, authorId: String, userId: String) async throws { likedIds.append(sessionId) }
        func unlikeSession(sessionId: String, authorId: String, userId: String) async throws { }
        func saveWorkoutTemplate(workoutTemplate: WorkoutTemplateModel, image: PlatformImage?) async throws { }

        func fetchFollowers(userId: String) async throws -> [UserModel] {
            fetchedFollowerIds.append(userId)
            if let fetchError { throw fetchError }
            return followers
        }

        func followUser(userId: String) async throws {
            if let followError { throw followError }
            currentUser = UserModel(userId: "me", followingIds: (currentUser?.followingIds ?? []) + [userId])
        }

        func unfollowUser(userId: String) async throws {
            if let followError { throw followError }
            currentUser = UserModel(userId: "me", followingIds: (currentUser?.followingIds ?? []).filter { $0 != userId })
        }

        var sentFollowRequestIds: Set<String> = []
        func sendFollowRequest(to user: UserModel) async throws {
            if let followError { throw followError }
            sentFollowRequestIds.insert(user.userId)
        }
        func cancelFollowRequest(userId: String) async throws { sentFollowRequestIds.remove(userId) }

        var usersById: [String: UserModel] = [:]
        private(set) var fetchedUserIds: [[String]] = []
        func fetchUsers(userIds: [String]) async throws -> [UserModel] {
            fetchedUserIds.append(userIds)
            return userIds.compactMap { usersById[$0] }
        }

        private(set) var blockedIds: [String] = []
        private(set) var unblockedIds: [String] = []
        private(set) var reports: [String] = []

        /// Mirrors `UserManager.blockUser`: the block and the unfollow land together.
        func blockUser(userId: String) async throws {
            blockedIds.append(userId)
            currentUser = UserModel(
                userId: "me",
                blockedUserIds: (currentUser?.blockedUserIds ?? []) + [userId],
                followingIds: (currentUser?.followingIds ?? []).filter { $0 != userId }
            )
        }

        func unblockUser(userId: String) async throws {
            unblockedIds.append(userId)
            currentUser = UserModel(
                userId: "me",
                blockedUserIds: (currentUser?.blockedUserIds ?? []).filter { $0 != userId },
                followingIds: currentUser?.followingIds
            )
        }

        func report(
            contentType: ReportContentType,
            contentId: String,
            authorUserId: String?,
            reason: ReportReason,
            notes: String?
        ) async throws {
            reports.append("\(contentType.rawValue)|\(contentId)|\(authorUserId ?? "")|\(reason.rawValue)")
        }
    }

    final class Router: SocialProfileRouter {
        let router: AnyRouter = TestRouting.anyRouter
        private(set) var followersDelegates: [FollowersListDelegate] = []
        private(set) var alertTitles: [String] = []

        func showFollowersList(delegate: FollowersListDelegate) {
            followersDelegates.append(delegate)
        }

        private(set) var weeklyGoalShownCount = 0
        func showWeeklyGoalView() { weeklyGoalShownCount += 1 }

        private(set) var more: PersonMoreDelegate?
        func showPersonMoreView(delegate: PersonMoreDelegate) { more = delegate }
        private(set) var shown: [String] = []
        private(set) var sent: ShareToFollowerDelegate?
        func showWorkoutSessionDetailView(delegate: WorkoutSessionDetailDelegate) { shown.append("session:\(delegate.initialSession.id)") }
        func showShareToFollowerView(delegate: ShareToFollowerDelegate) { sent = delegate }
        func showSettingsView() { shown.append("settings") }
        func showEditProfileView(delegate: EditProfileDelegate) { shown.append("editProfile") }
        func showShareSheet(items: [Any]) { shown.append("share") }
        func showInviteFriendView() { shown.append("invite") }
        func showTakeBreakView() { shown.append("break") }
        func showAuthView() { shown.append("auth") }
        func showWorkoutTrackerView() { shown.append("tracker") }
        private(set) var week: ProfileWeekDelegate?
        func showProfileWeekView(delegate: ProfileWeekDelegate) { week = delegate }
        private(set) var profile: SocialProfileDelegate?
        func showSocialProfileView(delegate: SocialProfileDelegate) { profile = delegate }
        func showCommentsView(delegate: CommentsDelegate) { }
        func showWorkoutTemplateDetailView(delegate: WorkoutTemplateDetailDelegate) { }

        func showAlert(title: String, subtitle: String?, buttons: (@Sendable () -> AnyView)?) {
            alertTitles.append(title)
        }
        func showSimpleAlert(title: String, subtitle: String?) {
            alertTitles.append(title)
        }
    }

    struct Screen {
        let presenter: SocialProfilePresenter
        let interactor: Interactor
        let router: Router
    }

    func makeScreen() -> Screen {
        let interactor = Interactor()
        let router = Router()
        return Screen(
            presenter: SocialProfilePresenter(interactor: interactor, router: router),
            interactor: interactor,
            router: router
        )
    }

    func profile(_ id: String, following: [String]?) -> SocialProfileDelegate {
        SocialProfileDelegate(user: UserModel(userId: id, followingIds: following))
    }

    /// Another user's sessions load on appear; the section shows a spinner until they land rather
    /// than flashing "No workouts yet".
    @Test("Test Sessions Show Loading Until The Fetch Lands")
    func testSessionsShowLoadingUntilTheFetchLands() async {
        let screen = makeScreen()

        screen.presenter.onViewAppear(delegate: profile("friend", following: []))
        #expect(screen.presenter.isLoadingSessions)

        #expect(await TestManagers.eventually(timeout: .seconds(5)) { !screen.presenter.isLoadingSessions })
        #expect(screen.interactor.fetchedSessionAuthorIds == ["friend"])
    }

    /// Each list is fetched for the reader when asked for, and only followers can be removed.
    @Test("Test The Readers Own Two Lists Open With Their People")
    func testTheReadersOwnTwoListsOpenWithTheirPeople() async {
        let screen = makeScreen()
        screen.interactor.currentUser = UserModel(userId: "me", followingIds: ["b"])
        screen.interactor.followers = [DashboardFixture.user("a")]
        screen.interactor.usersById = ["b": DashboardFixture.user("b")]
        screen.presenter.onViewAppear(delegate: profile("me", following: []))
        #expect(screen.interactor.fetchedFollowerIds.isEmpty)

        screen.presenter.onFollowersPressed()
        #expect(await TestManagers.eventually { screen.router.followersDelegates.count == 1 })
        screen.presenter.onFollowingPressed()
        #expect(await TestManagers.eventually { screen.router.followersDelegates.count == 2 })

        #expect(screen.interactor.fetchedFollowerIds == ["me"])
        #expect(screen.router.followersDelegates.map(\.title) == ["Followers", "Following"])
        #expect(screen.router.followersDelegates.map { $0.followers.map(\.userId) } == [["a"], ["b"]])
        #expect(screen.router.followersDelegates.map(\.canRemoveFollowers) == [true, false])
    }

    @Test("Test Nobody Elses Lists Open")
    func testNobodyElsesListsOpen() async {
        let screen = makeScreen()
        screen.presenter.onViewAppear(delegate: profile("friend", following: ["a"]))
        #expect(await TestManagers.eventually { !screen.presenter.isLoadingSessions })

        screen.presenter.onFollowersPressed()
        screen.presenter.onFollowingPressed()

        #expect(screen.interactor.fetchedFollowerIds.isEmpty)
        #expect(screen.interactor.fetchedUserIds.isEmpty)
        #expect(screen.router.followersDelegates.isEmpty)
    }

    /// An empty list would say nobody follows them.
    @Test("Test A Failed Follower Fetch Says So")
    func testAFailedFollowerFetchSaysSo() async {
        let screen = makeScreen()
        screen.interactor.fetchError = DashboardTestError.failed
        screen.presenter.onViewAppear(delegate: profile("me", following: []))

        screen.presenter.onFollowersPressed()

        #expect(await TestManagers.eventually { screen.router.alertTitles == ["Unable to Load Followers"] })
        #expect(screen.router.followersDelegates.isEmpty)
    }

    /// The button reads the reader's own following list, so following flips it and unfollowing
    /// flips it back — and the reader's own profile never shows one.
    @Test("Test Following A Profile Flips The Button And Is Tracked")
    func testFollowingAProfileFlipsTheButtonAndIsTracked() async {
        let screen = makeScreen()
        screen.presenter.onViewAppear(delegate: profile("friend", following: []))
        #expect(!screen.presenter.isFollowing)
        #expect(!screen.presenter.isOwnProfile)

        screen.presenter.onFollowButtonPressed()
        await TestManagers.eventually { screen.presenter.isFollowing }

        screen.presenter.onFollowButtonPressed()
        await TestManagers.eventually { !screen.presenter.isFollowing }

        #expect(screen.interactor.trackedEventNames.filter { $0.hasPrefix("SocialProfileView_") } == [
            "SocialProfileView_Follow_Pressed", "SocialProfileView_Unfollow_Pressed"
        ])
        let flowEvents = ["FollowFlow_Follow_Start", "FollowFlow_Follow_Success", "FollowFlow_Unfollow_Start", "FollowFlow_Unfollow_Success"]
        #expect(await TestManagers.eventually {
            Set(screen.interactor.trackedEventNames.filter { $0.hasPrefix("FollowFlow_") }) == Set(flowEvents)
        })
        #expect(screen.router.alertTitles.isEmpty)
    }

    @Test("Test The Readers Own Profile Has No Follow Button")
    func testTheReadersOwnProfileHasNoFollowButton() {
        let screen = makeScreen()
        screen.presenter.onViewAppear(delegate: profile("me", following: []))

        #expect(screen.presenter.isOwnProfile)
    }

    /// A failed follow leaves the button where it was and says so, rather than silently pretending.
    @Test("Test A Failed Follow Shows An Alert And Leaves The Button")
    func testAFailedFollowShowsAnAlertAndLeavesTheButton() async {
        let screen = makeScreen()
        screen.interactor.followError = DashboardTestError.failed
        screen.presenter.onViewAppear(delegate: profile("friend", following: []))

        screen.presenter.onFollowButtonPressed()
        await TestManagers.eventually { !screen.router.alertTitles.isEmpty }

        #expect(screen.router.alertTitles == ["Unable to follow user"])
        #expect(!screen.presenter.isFollowing)
    }

    private func privateProfile(_ id: String, following: [String] = []) -> SocialProfileDelegate {
        SocialProfileDelegate(user: UserModel(userId: id, followingIds: following, isPrivate: true))
    }

    /// Instagram's rule: a private profile is open to its owner and its followers, and locked to
    /// everyone else — including someone the profile follows but who does not follow it back.
    @Test("Test A Private Profile Is Open Only To Its Owner And Followers")
    func testAPrivateProfileIsOpenOnlyToItsOwnerAndFollowers() {
        let screen = makeScreen()

        screen.presenter.onViewAppear(delegate: privateProfile("friend"))
        #expect(screen.presenter.isLocked)
        screen.presenter.onFollowersPressed()
        screen.presenter.onFollowingPressed()
        #expect(screen.router.followersDelegates.isEmpty)

        // The profile following the reader is not the reader following the profile.
        screen.presenter.onViewAppear(delegate: privateProfile("friend", following: ["me"]))
        #expect(screen.presenter.isLocked)

        screen.interactor.currentUser = UserModel(userId: "me", followingIds: ["friend"])
        screen.presenter.onViewAppear(delegate: privateProfile("friend"))
        #expect(!screen.presenter.isLocked)

        screen.presenter.onViewAppear(delegate: privateProfile("me"))
        #expect(!screen.presenter.isLocked)

        screen.presenter.onViewAppear(delegate: profile("stranger", following: []))
        #expect(!screen.presenter.isLocked)
    }

    /// A pending request does not open the profile; only the follow the accepted request becomes does.
    @Test("Test A Pending Request Keeps A Private Profile Locked")
    func testAPendingRequestKeepsAPrivateProfileLocked() {
        let screen = makeScreen()
        screen.interactor.sentFollowRequestIds = ["friend"]

        screen.presenter.onViewAppear(delegate: privateProfile("friend"))

        #expect(screen.presenter.followState == .requested)
        #expect(screen.presenter.isLocked)
    }

    /// Following a public profile is immediate; following a private one sends a request, the
    /// button reads Requested, and tapping it again takes the request back.
    @Test("Test Following A Private Profile Requests And Tapping Again Cancels")
    func testFollowingAPrivateProfileRequestsAndTappingAgainCancels() async {
        let screen = makeScreen()
        screen.presenter.onViewAppear(delegate: privateProfile("friend"))
        #expect(screen.presenter.followState == .follow)

        screen.presenter.onFollowButtonPressed()
        await TestManagers.eventually { screen.presenter.followState == .requested }
        #expect(!screen.presenter.isFollowing)
        #expect(screen.interactor.currentUser?.followingIds?.contains("friend") != true)

        screen.presenter.onFollowButtonPressed()
        await TestManagers.eventually { screen.presenter.followState == .follow }

        #expect(screen.interactor.sentFollowRequestIds.isEmpty)
        #expect(screen.interactor.trackedEventNames.filter { $0.hasPrefix("SocialProfileView_") } == [
            "SocialProfileView_Follow_Pressed", "SocialProfileView_CancelRequest_Pressed"
        ])
        let flowEvents = ["FollowFlow_RequestFollow_Start", "FollowFlow_RequestFollow_Success", "FollowFlow_CancelRequest_Start", "FollowFlow_CancelRequest_Success"]
        #expect(await TestManagers.eventually {
            Set(screen.interactor.trackedEventNames.filter { $0.hasPrefix("FollowFlow_") }) == Set(flowEvents)
        })
    }

    @Test("Test Following A Public Profile Is Immediate")
    func testFollowingAPublicProfileIsImmediate() async {
        let screen = makeScreen()
        screen.presenter.onViewAppear(delegate: profile("friend", following: []))

        screen.presenter.onFollowButtonPressed()
        await TestManagers.eventually { screen.presenter.followState == .following }

        #expect(screen.interactor.sentFollowRequestIds.isEmpty)
    }

    /// "Follows you" is the profile's following list naming the reader — never shown on the
    /// reader's own profile, and not implied by the reader following them.
    @Test("Test Follows You Reads The Profiles Following List")
    func testFollowsYouReadsTheProfilesFollowingList() {
        let screen = makeScreen()

        screen.presenter.onViewAppear(delegate: profile("friend", following: ["me"]))
        #expect(screen.presenter.followsYou)

        screen.interactor.currentUser = UserModel(userId: "me", followingIds: ["friend"])
        screen.presenter.onViewAppear(delegate: profile("friend", following: ["someone"]))
        #expect(!screen.presenter.followsYou)

        screen.presenter.onViewAppear(delegate: profile("me", following: ["me"]))
        #expect(!screen.presenter.followsYou)
    }

    // MARK: Sessions

    /// Someone else's sessions are fetched for their user id; a locked profile fetches nothing and
    /// shows nothing, even if sessions were somehow to hand.
    @Test("Test Appearing Fetches Sessions For The Profile And Never For A Locked One")
    func testAppearingFetchesSessionsForTheProfileAndNeverForALockedOne() async {
        let screen = makeScreen()
        screen.interactor.remoteSessions = [DashboardFixture.session(id: "s1", author: "friend", on: DashboardFixture.date(day: 2))]

        screen.presenter.onViewAppear(delegate: profile("friend", following: []))
        await TestManagers.eventually { !screen.presenter.sessions.isEmpty }
        #expect(screen.interactor.fetchedSessionAuthorIds == ["friend"])
        #expect(screen.presenter.sessions.map(\.id) == ["s1"])

        let locked = makeScreen()
        locked.interactor.remoteSessions = screen.interactor.remoteSessions
        locked.presenter.onViewAppear(delegate: privateProfile("stranger", following: ["me"]))
        // True from the moment a fetch is asked for, so none was.
        #expect(!locked.presenter.isLoadingSessions)
        #expect(locked.interactor.fetchedSessionAuthorIds.isEmpty)
        #expect(locked.presenter.sessions.isEmpty)
    }

    /// The reader's own profile reads the local history instead of going to the network.
    @Test("Test The Readers Own Profile Reads Local Sessions")
    func testTheReadersOwnProfileReadsLocalSessions() {
        let screen = makeScreen()
        screen.interactor.workoutSessions = [DashboardFixture.session(id: "mine", on: DashboardFixture.date(day: 3))]

        screen.presenter.onViewAppear(delegate: profile("me", following: []))
        // True from the moment a fetch is asked for, so none was.
        #expect(!screen.presenter.isLoadingSessions)

        #expect(screen.interactor.fetchedSessionAuthorIds.isEmpty)
        #expect(screen.presenter.sessions.map(\.id) == ["mine"])
    }

    /// Only finished, non-rest sessions are shown, newest first.
    @Test("Test Unfinished And Rest Sessions Are Excluded And Newest Comes First")
    func testUnfinishedAndRestSessionsAreExcludedAndNewestComesFirst() {
        let screen = makeScreen()
        screen.interactor.workoutSessions = [
            DashboardFixture.session(id: "old", on: DashboardFixture.date(day: 1)),
            DashboardFixture.session(id: "open", on: DashboardFixture.date(day: 5), finished: false),
            DashboardFixture.session(id: "rest", on: DashboardFixture.date(day: 6), isRestDay: true),
            DashboardFixture.session(id: "new", on: DashboardFixture.date(day: 4))
        ]

        screen.presenter.onViewAppear(delegate: profile("me", following: []))

        #expect(screen.presenter.sessions.map(\.id) == ["new", "old"])
    }

    /// The mesocycle line names the reader's own mesocycle, and nobody else's without a fetch.
    @Test("Test The Program Line Shows Only On The Readers Own Profile")
    func testTheMesocycleLineShowsOnlyOnTheReadersOwnProfile() {
        let screen = makeScreen()
        screen.interactor.activeMesocycle = Mesocycle(authorId: "me", name: "5/3/1", icon: "dumbbell", colour: "blue")

        screen.presenter.onViewAppear(delegate: profile("me", following: []))
        #expect(screen.presenter.mesocycleName == "5/3/1")

        screen.presenter.onViewAppear(delegate: profile("friend", following: []))
        #expect(screen.presenter.mesocycleName == nil)
    }

    @Test("Test Leaving The Profile Is Tracked")
    func testLeavingTheProfileIsTracked() {
        let screen = makeScreen()

        screen.presenter.onViewDisappear(delegate: profile("friend", following: []))

        #expect(screen.interactor.trackedEventNames == ["SocialProfileView_Disappear"])
    }

    // MARK: Blocking and reporting

    /// Blocking asks first, since it also unfollows and hides the person everywhere. Nothing is
    /// written until the reader confirms.
    @Test("Test Blocking Asks For Confirmation Then Blocks")
    func testBlockingAsksForConfirmationThenBlocks() async {
        let screen = makeScreen()
        screen.presenter.onViewAppear(delegate: SocialProfileDelegate(user: UserModel(userId: "friend", submittedFirstName: "Sam")))
        #expect(screen.presenter.moreChoices == [.report, .block])

        screen.presenter.onBlockMenuPressed()
        #expect(screen.router.alertTitles == ["Block Sam?"])
        #expect(screen.interactor.blockedIds.isEmpty)

        screen.presenter.onBlockConfirmed()
        await TestManagers.eventually { screen.presenter.isBlocked }

        #expect(screen.interactor.blockedIds == ["friend"])
        #expect(screen.presenter.moreChoices == [.unblock, .report])
        #expect(screen.presenter.showsFollowButton == false)
    }

    @Test("Test Blocking A Followed Profile Unfollows It")
    func testBlockingAFollowedProfileUnfollowsIt() async {
        let screen = makeScreen()
        screen.interactor.currentUser = UserModel(userId: "me", followingIds: ["friend"])
        screen.presenter.onViewAppear(delegate: profile("friend", following: []))
        #expect(screen.presenter.isFollowing)

        screen.presenter.onBlockConfirmed()
        await TestManagers.eventually { screen.presenter.isBlocked }

        #expect(!screen.presenter.isFollowing)
    }

    /// Unblocking is not destructive, so it goes straight through.
    @Test("Test Unblocking Needs No Confirmation")
    func testUnblockingNeedsNoConfirmation() async {
        let screen = makeScreen()
        screen.interactor.currentUser = UserModel(userId: "me", blockedUserIds: ["friend"])
        screen.presenter.onViewAppear(delegate: profile("friend", following: []))

        screen.presenter.onBlockMenuPressed()
        await TestManagers.eventually { !screen.presenter.isBlocked }

        #expect(screen.interactor.unblockedIds == ["friend"])
        #expect(screen.router.alertTitles.isEmpty)
    }

    @Test("Test Reporting A Profile Sends The User")
    func testReportingAProfileSendsTheUser() async {
        let screen = makeScreen()
        screen.presenter.onViewAppear(delegate: profile("friend", following: []))

        screen.presenter.onReportPressed()
        // The report is a sheet now, not an alert, so the flow holds what is being reported.
        #expect(screen.presenter.reportFlow.title == "Report Profile")
        #expect(screen.interactor.reports.isEmpty)

        screen.presenter.reportFlow.onReasonSelected(.harassment)
        screen.presenter.reportFlow.onSendPressed()
        await TestManagers.eventually { !screen.interactor.reports.isEmpty }

        #expect(screen.interactor.reports == ["user|friend|friend|harassment"])
    }
}

// MARK: - Own profile

extension SocialProfilePresenterTests {

    /// Edit Profile saves to `currentUser`; the header must show that, not the copy it opened with.
    @Test("Test The Readers Own Profile Shows The Live User")
    func testTheReadersOwnProfileShowsTheLiveUser() {
        let screen = makeScreen()
        screen.presenter.onViewAppear(delegate: SocialProfileDelegate(user: DashboardFixture.user("me", firstName: "Old")))

        screen.interactor.currentUser = DashboardFixture.user("me", firstName: "New")

        #expect(screen.presenter.user?.submittedFirstName == "New")
    }

    @Test("Test The Owners Buttons Open Settings, Edit Profile And The Share Sheet")
    func testTheOwnersButtonsOpenSettingsEditProfileAndTheShareSheet() async {
        let screen = makeScreen()
        screen.presenter.onViewAppear(delegate: profile("me", following: []))

        screen.presenter.onSettingsPressed()
        screen.presenter.onEditProfilePressed()
        await screen.presenter.onShareProfilePressed()

        #expect(screen.router.shown == ["settings", "editProfile", "share"])
    }

    @Test("Test This Week Counts Only The Current Weeks Sessions")
    func testThisWeekCountsOnlyTheCurrentWeeksSessions() {
        let screen = makeScreen()
        let lastMonth = Calendar.current.date(byAdding: .month, value: -1, to: .now) ?? .distantPast
        screen.interactor.workoutSessions = [
            DashboardFixture.session(id: "now", on: .now.addingTimeInterval(-3600)),
            DashboardFixture.session(id: "old", on: lastMonth)
        ]
        screen.presenter.onViewAppear(delegate: profile("me", following: []))

        #expect(screen.presenter.thisWeekWorkouts == 1)
    }

    // MARK: Sending something

    /// Only someone who follows back can be sent a plan, and only the reader's own workouts are offered.
    @Test("Only a friend who follows back can be sent the reader's own workouts")
    func sendingNeedsAFollowBack() throws {
        let screen = makeScreen()
        screen.interactor.currentUser = UserModel(userId: "me", followingIds: ["friend"])
        let mine = WorkoutTemplateModel(authorId: "me", name: "Push")
        screen.interactor.allWorkoutTemplates = [WorkoutTemplateModel(authorId: "someone", name: "Theirs"), mine]

        screen.presenter.onViewAppear(delegate: profile("friend", following: []))
        #expect(!screen.presenter.canSend)

        screen.presenter.onViewAppear(delegate: profile("friend", following: ["me"]))
        #expect(screen.presenter.canSend)
        let payload = try #require(screen.presenter.sendable.first)
        #expect(payload.name == mine.name)

        screen.presenter.onSendPressed(payload)
        #expect(screen.router.sent?.recipientId == "friend")
    }
}
