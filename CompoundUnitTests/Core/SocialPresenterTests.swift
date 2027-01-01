//
//  SocialPresenterTests.swift
//  CompoundUnitTests
//
//  Created by Andrew Coyle on 21/09/2026.
//

import Testing
import Foundation
import SwiftUI
@testable import Compound

enum DashboardTestError: Error { case failed }

/// Fixtures for the Social tab and the screens behind it.
///
/// Dates are fixed and deliberately not today, so anything reaching for the current date instead of
/// the one it was handed fails rather than passing by coincidence.
@MainActor
enum DashboardFixture {
    static let calendar = Calendar.current

    static func date(month: Int = 3, day: Int, hour: Int = 9) -> Date {
        calendar.date(from: DateComponents(year: 2026, month: month, day: day, hour: hour)) ?? .distantPast
    }

    static func user(_ id: String, firstName: String? = nil) -> UserModel {
        UserModel(userId: id, submittedFirstName: firstName ?? id, didCompleteOnboarding: true)
    }

    /// A finished, non-rest session unless told otherwise — the only shape Social is meant to show.
    static func session(
        id: String,
        author: String = "me",
        name: String = "Push Day",
        on date: Date,
        finished: Bool = true,
        isRestDay: Bool = false,
        likedBy: [String] = [],
        exercises: [WorkoutExerciseModel] = []
    ) -> WorkoutSessionModel {
        WorkoutSessionModel(
            id: id,
            authorId: author,
            name: name,
            dateCreated: date,
            endedAt: finished ? date.addingTimeInterval(3600) : nil,
            exercises: exercises,
            isRestDay: isRestDay,
            likedByUserIds: likedBy
        )
    }
}

// MARK: - Social

/// The Social tab around the bar: pushes, the bell and whose name is on a workout. The bar itself is in
/// `SocialBarPresenterTests`.
///
/// `dismissScreen()` and `showLoadingModal()` are `GlobalRouter` extension methods and dispatch
/// statically, so a double can never see them; the alert methods are requirements and this double
/// really does intercept them.
@MainActor
struct SocialFeedPresenterTests {

    /// Internal rather than private so `SocialCirclePresenterTests` can share the doubles.
    final class Interactor: SpyGlobalInteractor, SocialInteractor {
        var userId: String? = "me"
        // MARK: - Breaks
        var breakUntil: Date?
        var friendsAway: [String: Date] = [:]
        func friendAwayUntil(_ userId: String) -> Date? { friendsAway[userId] }
        func endBreak() async throws { breakUntil = nil }
        /// Nil makes every code unknown; set it to accept a code as coming from that person.
        var acceptedInviter: UserModel?
        private(set) var acceptedInviteCodes: [String] = []
        func acceptInvite(code: String) async throws -> (inviter: UserModel, acceptance: InviteAcceptance) {
            guard let acceptedInviter else { throw InviteError.notFound }
            acceptedInviteCodes.append(code)
            return (acceptedInviter, InviteAcceptance(inviterId: acceptedInviter.userId, youFollow: .following, theyFollow: .following))
        }
        // MARK: - The card's workout
        var allExercises: [ExerciseModel] = []
        var allWorkoutTemplates: [WorkoutTemplateModel] = []
        private(set) var likedSessionIds: [String] = []
        func workoutSessions(authoredBy authorId: String) -> [WorkoutSessionModel] {
            (workoutSessions + followingWorkoutSessions).filter { $0.authorId == authorId }
        }
        func likeSession(sessionId: String, authorId: String, userId: String) async throws { likedSessionIds.append(sessionId) }
        func unlikeSession(sessionId: String, authorId: String, userId: String) async throws { likedSessionIds.removeAll { $0 == sessionId } }
        func saveWorkoutTemplate(workoutTemplate: WorkoutTemplateModel, image: PlatformImage?) async throws { allWorkoutTemplates.append(workoutTemplate) }
        func report(contentType: ReportContentType, contentId: String, authorUserId: String?, reason: ReportReason, notes: String?) async throws { }
        var userImageUrl: String?
        var privateUserSettings = PrivateUserSettings()
        var currentUser: UserModel? = DashboardFixture.user("me")
        var draftMeal: MealLogModel?

        var workoutSessions: [WorkoutSessionModel] = []
        var activityNotifications: [ActivityNotificationModel] = []
        var incomingFollowRequests: [FollowRequestModel] = []
        var followingWorkoutSessions: [WorkoutSessionModel] = []
        var followingUsers: [UserModel] = []
        var activeMesocycle: Mesocycle?
        var totals: DailyMacroTarget?
        var target: DailyMacroTarget?
        var notificationsError: Error?
        private(set) var deletedDraftCount = 0
        private(set) var fetchedNotificationsCount = 0
        private(set) var followedUserIds: [String] = []
        private(set) var unfollowedUserIds: [String] = []
        private(set) var totalsDayKeys: [String] = []
        var nudgedUserIdsToday: Set<String> = []
        var nudgeError: Error?
        private(set) var nudgeWrites: [String] = []

        func getUser(userId: String) async throws -> UserModel {
            guard let user = followingUsers.first(where: { $0.userId == userId }) else { throw URLError(.fileDoesNotExist) }
            return user
        }

        var shares: [ShareModel] = []
        func fetchShare(id: String) async throws -> ShareModel {
            guard let share = shares.first(where: { $0.id == id }) else { throw URLError(.fileDoesNotExist) }
            return share
        }

        func fetchChallenge(id: String) async throws -> ChallengeModel {
            guard let challenge = challenges.first(where: { $0.id == id }) else { throw URLError(.fileDoesNotExist) }
            return challenge
        }

        func deleteDraftMeal() throws {
            deletedDraftCount += 1
            draftMeal = nil
        }

        func followUser(userId: String) async throws { followedUserIds.append(userId) }

        func unfollowUser(userId: String) async throws { unfollowedUserIds.append(userId) }

        var privacyError: Error?
        private(set) var privacyWrites: [Bool] = []
        func updatePrivacy(isPrivate: Bool) async throws {
            if let privacyError { throw privacyError }
            privacyWrites.append(isPrivate)
        }

        func nudgeUser(userId: String) async throws {
            if let nudgeError { throw nudgeError }
            nudgeWrites.append(userId)
            nudgedUserIdsToday.insert(userId)
        }
        var sentFollowRequestIds: Set<String> = []
        func sendFollowRequest(to user: UserModel) async throws { sentFollowRequestIds.insert(user.userId) }
        func cancelFollowRequest(userId: String) async throws { sentFollowRequestIds.remove(userId) }

        func fetchActivityNotifications() async throws {
            fetchedNotificationsCount += 1
            if let notificationsError { throw notificationsError }
        }

        func getDailyTotals(dayKey: String) throws -> DailyMacroTarget {
            totalsDayKeys.append(dayKey)
            guard let totals else { throw DashboardTestError.failed }
            return totals
        }

        func getDailyTarget(for date: Date, userId: String) async throws -> DailyMacroTarget? {
            target
        }

        var fetchableSessions: [WorkoutSessionModel] = []

        func fetchWorkoutSession(id: String, authorId: String) async throws -> WorkoutSessionModel {
            guard let session = fetchableSessions.first(where: { $0.id == id && $0.authorId == authorId }) else {
                throw DashboardTestError.failed
            }
            return session
        }

        // MARK: - Challenges
        var challenges: [ChallengeModel] = []
        var challengeProgressById: [String: [String: Int]] = [:]
        private(set) var challengeRefreshCount = 0
        func challengeProgress(challengeId: String) -> [String: Int] { challengeProgressById[challengeId] ?? [:] }
        func refreshChallenges() async throws { challengeRefreshCount += 1 }
        // MARK: - FeedLoading
        var hasLoadedFollowingSessions = true
    }

    /// `showDevSettingsView()` is declared unguarded: the protocol wraps it in `#if DEV || MOCK` but
    /// the test target builds without those flags.
    final class Router: SocialRouter {
        let router: AnyRouter = TestRouting.anyRouter
        private(set) var shown: [String] = []
        private(set) var alertTitles: [String] = []
        private(set) var addMealDelegates: [AddMealDelegate] = []

        func showDevSettingsView() { shown.append("devSettings") }
        func showProfileViewZoom(transitionId: String?, namespace: Namespace.ID) { shown.append("profile") }
        func showNotificationsView() { shown.append("notifications") }
        func showNutritionView() { shown.append("nutrition") }
        func showSocialProfileView(delegate: SocialProfileDelegate) { shown.append("socialProfile:\(delegate.user.userId)") }
        func showWorkoutSessionDetailView(delegate: WorkoutSessionDetailDelegate) { shown.append("session:\(delegate.initialSession.id)") }
        func showWorkoutSessionThread(delegate: WorkoutSessionDetailDelegate) { shown.append("thread:\(delegate.initialSession.id)") }
        func showSharedItemView(delegate: SharedItemDelegate) { shown.append("share:\(delegate.share.id)|\(delegate.senderName)") }
        func showEditUsernameView() { shown.append("editUsername") }
        func showWeeklyGoalView() { shown.append("weeklyGoal") }
        // MARK: - Challenges
        func showChallengeDetailView(delegate: ChallengeDetailDelegate) { shown.append("challenge:\(delegate.challenge.id)") }
        func showCreateChallengeView() { shown.append("createChallenge") }
        func showNewGroupView(delegate: NewGroupDelegate) { shown.append("newGroup:\(delegate.group?.id ?? "")") }
        func showGroupInvitationView(delegate: GroupInvitationDelegate) { shown.append("groupInvitation:\(delegate.group.id)") }
        func showFindPeopleView() { shown.append("findPeople") }
        func showInviteFriendView() { shown.append("inviteFriend") }
        func showInviteCodeView() { shown.append("inviteCode") }
        func showBarPeopleView() { shown.append("bar") }
        func showTakeBreakView() { shown.append("takeBreak") }
        func showCirclePeopleView() { shown.append("everyone") }
        func showCommentsView(delegate: CommentsDelegate) { shown.append("comments") }
        func showWorkoutTemplateDetailView(delegate: WorkoutTemplateDetailDelegate) { shown.append("template") }
        func showShareToFollowerView(delegate: ShareToFollowerDelegate) { shown.append("send") }
        // MARK: - WeeklyReview
        func showShareSheet(items: [Any]) { shown.append("share: \(items.first as? String ?? "")") }

        func showAddMealView(delegate: AddMealDelegate) {
            shown.append("addMeal")
            addMealDelegates.append(delegate)
        }

        func showAlert(title: String, error: Error) {
            alertTitles.append(title)
        }

        func showAlert(title: String, subtitle: String?, buttons: (@Sendable () -> AnyView)?) {
            alertTitles.append(title)
        }

        func showSimpleAlert(title: String, subtitle: String?) {
            alertTitles.append(title)
        }

        func showConfirmationDialog(title: String, subtitle: String?, buttons: (@Sendable () -> AnyView)?) {
            alertTitles.append(title)
        }
    }

    private struct Screen {
        let presenter: SocialPresenter
        let interactor: Interactor
        let router: Router
        let delegate = SocialDelegate()
    }

    private func makeScreen() -> Screen {
        let interactor = Interactor()
        let router = Router()
        return Screen(
            presenter: SocialPresenter(interactor: interactor, router: router),
            interactor: interactor,
            router: router
        )
    }

    // MARK: Opening a session from a push

    /// A push tap relayed by the tab bar opens the session it names, and a comment or mention
    /// opens its thread on top.
    @Test("Test A Session Push Opens The Session And A Comment Push Its Thread")
    func testASessionPushOpensTheSessionAndACommentPushItsThread() async {
        let screen = makeScreen()
        screen.interactor.fetchableSessions = [DashboardFixture.session(id: "s1", author: "friend", on: DashboardFixture.date(day: 2))]

        screen.presenter.onOpenWorkoutSessionNotificationReceived(Notification(
            name: Constants.openWorkoutSession, object: nil,
            userInfo: ["session_id": "s1", "session_author_id": "friend", "type": "like"]
        ))
        await TestManagers.eventually { screen.router.shown == ["session:s1"] }
        screen.presenter.onOpenWorkoutSessionNotificationReceived(Notification(
            name: Constants.openWorkoutSession, object: nil,
            userInfo: ["session_id": "s1", "session_author_id": "friend", "type": "mention"]
        ))
        await TestManagers.eventually { screen.router.shown.count == 2 }

        #expect(screen.router.shown == ["session:s1", "thread:s1"])
    }

    /// Best effort: a session that cannot be fetched leaves the user on the Dashboard, with no alert.
    @Test("Test A Session Push That Cannot Be Fetched Does Nothing")
    func testASessionPushThatCannotBeFetchedDoesNothing() async {
        let screen = makeScreen()

        screen.presenter.onOpenWorkoutSessionNotificationReceived(Notification(
            name: Constants.openWorkoutSession, object: nil,
            userInfo: ["session_id": "gone", "session_author_id": "friend", "type": "comment"]
        ))
        await TestManagers.eventually(timeout: .milliseconds(200)) { !screen.router.shown.isEmpty }

        #expect(screen.router.shown.isEmpty)
        #expect(screen.router.alertTitles.isEmpty)
    }

    @Test("Test A Push About A Person Opens Them, And One That Is Gone Opens Nothing")
    func testAPersonPushOpensThem() async {
        let screen = makeScreen()
        screen.interactor.followingUsers = [DashboardFixture.user("friend")]

        for id in ["gone", "friend"] {
            screen.presenter.onOpenFriendsItemReceived(Notification(
                name: Constants.openFriendsItem, object: nil, userInfo: ["type": "follow", "actor_id": id]
            ))
        }

        #expect(await TestManagers.eventually { !screen.router.shown.isEmpty })
        #expect(screen.router.shown == ["socialProfile:friend"])
        #expect(screen.router.alertTitles.isEmpty)
    }

    // MARK: Authorship

    /// Every row carries a name and a face. Taking the author from the followed-users list means a
    /// session can only ever be shown under the person who actually logged it.
    @Test("Test A Followed Users Session Is Attributed To Them")
    func testAFollowedUsersSessionIsAttributedToThem() {
        let screen = makeScreen()
        let friend = DashboardFixture.user("friend")
        let other = DashboardFixture.user("other")
        screen.interactor.followingUsers = [other, friend]
        let session = DashboardFixture.session(id: "theirs", author: "friend", on: DashboardFixture.date(day: 2))

        #expect(screen.presenter.author(for: session)?.userId == friend.userId)
    }

    /// The signed-in user is not in their own following list, so without this their own sessions
    /// would have no author at all.
    @Test("Test Your Own Session Is Attributed To You")
    func testYourOwnSessionIsAttributedToYou() {
        let screen = makeScreen()
        let signedIn = DashboardFixture.user("me", firstName: "Andrew")
        screen.interactor.currentUser = signedIn
        let session = DashboardFixture.session(id: "mine", author: "me", on: DashboardFixture.date(day: 2))

        #expect(screen.presenter.author(for: session)?.userId == signedIn.userId)
    }

    /// A session from someone who is neither the signed-in user nor followed has nobody to name it
    /// after — the row must not fall back to whoever happens to be first.
    @Test("Test A Session From A Stranger Has No Author")
    func testASessionFromAStrangerHasNoAuthor() {
        let screen = makeScreen()
        screen.interactor.followingUsers = [DashboardFixture.user("friend")]
        let session = DashboardFixture.session(id: "theirs", author: "stranger", on: DashboardFixture.date(day: 2))

        #expect(screen.presenter.author(for: session) == nil)
    }

    // MARK: Notifications and navigation

    @Test("Test Activity Notifications Come Straight From The Interactor")
    func testActivityNotificationsComeStraightFromTheInteractor() {
        let screen = makeScreen()
        let notifications = ActivityNotificationModel.mocks
        screen.interactor.activityNotifications = notifications

        #expect(screen.presenter.activityNotifications.map(\.id) == notifications.map(\.id))
    }

    /// The badge is drawn from this, so a failed fetch has to leave the screen standing rather than
    /// surfacing an error over a dashboard.
    @Test("Test A Failed Notification Fetch Is Swallowed")
    func testAFailedNotificationFetchIsSwallowed() async {
        let screen = makeScreen()
        screen.interactor.notificationsError = DashboardTestError.failed

        await screen.presenter.loadNotifications()

        #expect(screen.interactor.fetchedNotificationsCount == 1)
    }

    /// The bell counts unread activity and pending follow requests together, and a request that
    /// arrives on the live listener raises it without any fetch.
    @Test("Test The Bell Badge Adds Pending Follow Requests")
    func testTheBellBadgeAddsPendingFollowRequests() {
        let screen = makeScreen()
        screen.interactor.activityNotifications = [false, true].enumerated().map { index, isRead in
            ActivityNotificationModel(
                id: "n\(index)", type: .like, actorId: "a", actorName: "A", actorImageUrl: nil,
                sessionId: "s", sessionAuthorId: "me", commentText: nil, dateCreated: DashboardFixture.date(day: 1), isRead: isRead
            )
        }
        #expect(screen.presenter.bellBadgeCount == 1)

        screen.interactor.incomingFollowRequests = ["fan", "friend"].map {
            FollowRequestModel(requesterId: $0, requesterName: $0, requesterImageUrl: nil, dateCreated: DashboardFixture.date(day: 1), status: .pending)
        }

        #expect(screen.presenter.bellBadgeCount == 3)
    }

    @Test("Test The Bell Opens The Notifications Screen")
    func testTheBellOpensTheNotificationsScreen() {
        let screen = makeScreen()

        screen.presenter.onPushNotificationsPressed()

        #expect(screen.router.shown == ["notifications"])
    }

    @Test("Test Appearing And Disappearing Are Tracked")
    func testAppearingAndDisappearingAreTracked() {
        let screen = makeScreen()

        screen.presenter.onViewAppear(delegate: screen.delegate)
        screen.presenter.onViewDisappear(delegate: screen.delegate)

        #expect(screen.interactor.trackedScreenEventNames == ["SocialView_Appear"])
        #expect(screen.interactor.trackedEventNames == ["SocialView_Disappear"])
    }
}
