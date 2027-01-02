//
//  AppShellTabBarPresenterTests.swift
//  CompoundUnitTests
//

import Testing
import Foundation
import SwiftUI
@testable import Compound

/// The tab bar, and the one thing anything outside the app can ask of it: show a particular tab.
///
/// The selection is keyed on `TabBarScreen.title` rather than an enum case, so a link and the
/// `TabView` have to agree on a string. These tests pin that agreement, and pin that an
/// unrecognised link does nothing at all — landing on an arbitrary tab is worse than ignoring it.
@MainActor
struct AppShellTabBarPresenterTests {

    private final class Interactor: SpyGlobalInteractor, TabBarInteractor {
        var activeSession: WorkoutSessionModel?
        var draftMeal: MealLogModel?
        var activityNotifications: [ActivityNotificationModel] = []
        var incomingFollowRequests: [FollowRequestModel] = []
        var userId: String? = "user-1"
        func deleteDraftMeal() throws { draftMeal = nil }
        /// The real one is `PushManager`; its gating is covered in `PushPendingDeepLinkTests`.
        var pendingDeepLink: DeepLink?

        func startTodaysWorkout(isShort: Bool) async throws -> Bool { false }

        func consumePendingDeepLink() -> DeepLink? {
            defer { pendingDeepLink = nil }
            return pendingDeepLink
        }

        private(set) var trackedParameters: [[String: Any]] = []

        override func trackEvent(eventName: String, parameters: [String: Any]?, type: LogType) {
            super.trackEvent(eventName: eventName, parameters: parameters, type: type)
            trackedParameters.append(parameters ?? [:])
        }
    }

    private final class Router: TabBarRouter {
        let router: AnyRouter = TestRouting.anyRouter
        func showWorkoutTrackerView() { }
        func showLogWeightView() { }
        func showAddMealView(delegate: AddMealDelegate) { }

        func showAlert(error: Error) { }
        func showAlert(title: String, subtitle: String?, buttons: (@Sendable () -> AnyView)?) { }
        func showSimpleAlert(title: String, subtitle: String?) { }
    }

    private struct Screen {
        let presenter: TabBarPresenter
        let interactor: Interactor
        let router: Router
    }

    private func makeScreen() -> Screen {
        let interactor = Interactor()
        let router = Router()
        return Screen(
            presenter: TabBarPresenter(interactor: interactor, router: router),
            interactor: interactor,
            router: router
        )
    }

    private func meal() -> MealLogModel {
        MealLogModel(authorId: "user-1", dayKey: "2026-03-04", date: Date(timeIntervalSince1970: 0), items: [])
    }

    /// The Social tab's badge is for something to answer: unread comments and mentions. A read
    /// one, or a like or follow, must not keep the badge up.
    @Test("Test The Social Badge Counts Only Unread Comments And Mentions")
    func testTheSocialBadgeCountsOnlyUnreadCommentsAndMentions() {
        let screen = makeScreen()
        #expect(screen.presenter.unreadActivityCount == 0)

        screen.interactor.activityNotifications = [
            activity(id: "1", type: .like, isRead: false),
            activity(id: "2", type: .follow, isRead: false),
            activity(id: "3", type: .comment, isRead: true),
            activity(id: "4", type: .mention, isRead: false)
        ]

        #expect(screen.presenter.unreadActivityCount == 1)
    }

    /// The tab the scene was left on comes back on appear, and a pending link still wins over it.
    @Test("Test The Last Tab Is Restored On Appear")
    func testTheLastTabIsRestoredOnAppear() {
        let screen = makeScreen()

        screen.presenter.onViewAppear(restoredTab: .nutrition)
        #expect(screen.presenter.selectedTab == .nutrition)

        screen.interactor.pendingDeepLink = DeepLink(pushUserInfo: ["deep_link": "compound://tab/progress"])
        screen.presenter.onViewAppear(restoredTab: .nutrition)
        #expect(screen.presenter.selectedTab == .progress)
    }

    /// A follow request waiting on an answer is something to act on, so it counts like unread activity.
    @Test("Test The Social Badge Includes Pending Follow Requests")
    func testTheSocialBadgeIncludesPendingFollowRequests() {
        let screen = makeScreen()
        screen.interactor.activityNotifications = [activity(id: "1", type: .comment, isRead: false)]
        screen.interactor.incomingFollowRequests = [
            FollowRequestModel(requesterId: "r1", requesterName: "R1", requesterImageUrl: nil, dateCreated: Date(), status: .pending),
            FollowRequestModel(requesterId: "r2", requesterName: "R2", requesterImageUrl: nil, dateCreated: Date(), status: .pending)
        ]

        #expect(screen.presenter.unreadActivityCount == 3)
    }

    private func activity(
        id: String,
        type: ActivityNotificationModel.ActivityType,
        isRead: Bool
    ) -> ActivityNotificationModel {
        ActivityNotificationModel(
            id: id, type: type, actorId: "a", actorName: "A", actorImageUrl: nil,
            sessionId: "", sessionAuthorId: "user-1", commentText: nil, dateCreated: Date(), isRead: isRead
        )
    }

    // MARK: - Where the app starts

    /// The tab bar opens on Today. Anyone who has not been sent anywhere lands here.
    @Test("Test The Tab Bar Opens On Today")
    func testTheTabBarOpensOnToday() {
        let screen = makeScreen()

        #expect(screen.presenter.selectedTab == .today)
    }

    // MARK: - Deep links

    /// A `compound://tab/...` link selects that tab. The title is what the `TabView` matches on, so
    /// this is the contract between the link and the UI.
    @Test("Test A Deep Link Selects The Tab It Names")
    func testADeepLinkSelectsTheTabItNames() throws {
        let screen = makeScreen()

        screen.presenter.onOpenURL(try #require(URL(string: "compound://tab/nutrition")))

        #expect(screen.presenter.selectedTab == .nutrition)
        #expect(screen.interactor.trackedEventNames == ["TabBarView_DeepLink_Tab"])
        #expect(screen.interactor.trackedParameters.first?["tab"] as? String == "nutrition")
    }

    /// The older query-string spelling still works, because links in that shape may already be out
    /// in the world and a link that silently does nothing looks like a broken app.
    @Test("Test The Older Query Style Link Still Works")
    func testTheOlderQueryStyleLinkStillWorks() throws {
        let screen = makeScreen()

        screen.presenter.onOpenURL(try #require(URL(string: "compound://tab?name=training")))

        #expect(screen.presenter.selectedTab == .training)
    }

    /// A link naming a tab that does not exist leaves the user where they were. Guessing would drop
    /// them somewhere they did not ask for, mid-whatever they were doing.
    @Test("Test An Unrecognised Link Leaves The Tab Alone")
    func testAnUnrecognisedLinkLeavesTheTabAlone() throws {
        let screen = makeScreen()
        screen.presenter.selectedTab = .training

        screen.presenter.onOpenURL(try #require(URL(string: "compound://tab/sleep")))
        screen.presenter.onOpenURL(try #require(URL(string: "https://example.com/tab/nutrition")))

        #expect(screen.presenter.selectedTab == .training)
        #expect(screen.interactor.trackedEventNames == [
            "TabBarView_DeepLink_Unrecognised",
            "TabBarView_DeepLink_Unrecognised"
        ])
    }

    /// A push tap and a link have to mean the same thing, or a notification sends the user
    /// somewhere other than the thing it was about.
    @Test("Test A Push Payload Selects The Same Tab As A Link")
    func testAPushPayloadSelectsTheSameTabAsALink() {
        let screen = makeScreen()

        screen.interactor.pendingDeepLink = DeepLink(pushUserInfo: ["deep_link": "compound://tab/progress"])
        screen.presenter.onPushNotificationReceived()

        #expect(screen.presenter.selectedTab == .progress)
    }

    /// The in-app route: a screen asking for another tab, without iOS prompting to open the app
    /// from itself.
    @Test("Test An In App Request Selects The Tab")
    func testAnInAppRequestSelectsTheTab() {
        let screen = makeScreen()

        screen.presenter.onSelectTabNotificationReceived(
            Notification(name: Constants.selectTab, object: nil, userInfo: ["tab": "social"])
        )

        #expect(screen.presenter.selectedTab == .social)
    }

    /// Tab names from before the split still land somewhere: links, push payloads and a saved scene
    /// can all carry them. "dashboard", "search" and "add" go to Today; "analytics" to Progress.
    @Test("Test Retired Tab Names Still Land", arguments: [
        ("dashboard", DeepLink.Tab.today),
        ("search", .today),
        ("add", .today),
        ("analytics", .progress)
    ])
    func testRetiredTabNamesStillLand(name: String, tab: DeepLink.Tab) throws {
        let screen = makeScreen()
        screen.presenter.selectedTab = .training

        screen.presenter.onOpenURL(try #require(URL(string: "compound://tab/\(name)")))
        #expect(screen.presenter.selectedTab == tab)

        screen.presenter.selectedTab = .training
        screen.presenter.onSelectTabNotificationReceived(
            Notification(name: Constants.selectTab, object: nil, userInfo: ["tab": name])
        )
        #expect(screen.presenter.selectedTab == tab)
        #expect(DeepLink.Tab(name: name) == tab)
    }

    /// A push with no destination in it is dropped silently. It is not an error — plenty of
    /// notifications have nowhere in particular to go.
    @Test("Test A Push With No Destination Is Ignored")
    func testAPushWithNoDestinationIsIgnored() {
        let screen = makeScreen()

        screen.interactor.pendingDeepLink = DeepLink(pushUserInfo: ["body": "hello"])
        screen.presenter.onPushNotificationReceived()
        screen.presenter.onSelectTabNotificationReceived(
            Notification(name: Constants.selectTab, object: nil, userInfo: nil)
        )

        #expect(screen.presenter.selectedTab == .today)
        #expect(screen.interactor.trackedEventNames.isEmpty)
    }

    /// A like, comment or mention push carries the session and its author; the tab bar lands on
    /// Social, which opens it. A comment or mention also opens the thread.
    @Test("Test A Session Push Parses Its Fields And Selects Social")
    func testASessionPushParsesItsFieldsAndSelectsSocial() {
        let payload: [AnyHashable: Any] = ["tab": "dashboard", "type": "mention", "session_id": "s1", "session_author_id": "u1", "actor_id": "a1"]
        #expect(DeepLink(pushUserInfo: payload) == .session(id: "s1", authorId: "u1", openComments: true))
        #expect(DeepLink(pushUserInfo: ["type": "like", "session_id": "s1", "session_author_id": "u1"]) == .session(id: "s1", authorId: "u1", openComments: false))
        // A follow has no session, so it is just the tab it names.
        #expect(DeepLink(pushUserInfo: ["tab": "social", "type": "follow", "session_id": "", "session_author_id": ""]) == .tab(.social))

        let screen = makeScreen()
        screen.presenter.selectedTab = .training
        screen.interactor.pendingDeepLink = DeepLink(pushUserInfo: payload)
        screen.presenter.onPushNotificationReceived()

        #expect(screen.presenter.selectedTab == .social)
        #expect(screen.interactor.trackedEventNames == ["TabBarView_DeepLink_Session"])
    }

    /// A follow-request push lands on Social and asks it to open the notifications screen, even if
    /// it also carries a tab.
    @Test("Test A Follow Request Push Opens Notifications From Social")
    func testAFollowRequestPushOpensNotificationsFromSocial() async {
        let payload: [AnyHashable: Any] = ["tab": "dashboard", "type": "follow_request", "session_id": "", "session_author_id": "", "actor_id": "a1"]
        #expect(DeepLink(pushUserInfo: payload) == .notifications)

        let screen = makeScreen()
        screen.presenter.selectedTab = .training
        var opened = false
        let observer = NotificationCenter.default.addObserver(forName: Constants.openNotifications, object: nil, queue: .main) { _ in
            opened = true
        }
        defer { NotificationCenter.default.removeObserver(observer) }

        screen.interactor.pendingDeepLink = DeepLink(pushUserInfo: payload)
        screen.presenter.onPushNotificationReceived()

        #expect(await TestManagers.eventually { opened })
        #expect(screen.presenter.selectedTab == .social)
        #expect(screen.interactor.trackedEventNames == ["TabBarView_DeepLink_Notifications"])
    }

    /// A push tapped to launch the app is waiting before the tab bar exists; the tab bar takes it
    /// when it appears, and only once — a later appear or broadcast must not replay it.
    @Test("Test A Pending Push Is Routed On Appear Exactly Once")
    func testAPendingPushIsRoutedOnAppearExactlyOnce() {
        let screen = makeScreen()
        screen.interactor.pendingDeepLink = .tab(.nutrition)

        screen.presenter.onViewAppear()
        #expect(screen.presenter.selectedTab == .nutrition)

        screen.presenter.selectedTab = .training
        screen.presenter.onViewAppear()
        screen.presenter.onPushNotificationReceived()

        #expect(screen.presenter.selectedTab == .training)
        #expect(screen.interactor.trackedEventNames == ["TabBarView_DeepLink_Tab"])
    }

    // MARK: - The accessory above the tab bar

    /// The accessory is how a user gets back to a workout they walked away from, so it shows
    /// whenever one is running.
    @Test("Test A Running Workout Shows The Tab Accessory")
    func testARunningWorkoutShowsTheTabAccessory() {
        let screen = makeScreen()
        #expect(!screen.presenter.showTabAccessory)

        screen.interactor.activeSession = WorkoutSessionModel.mock

        #expect(screen.presenter.showTabAccessory)
    }

    /// And the same for a meal half-logged — an unfinished draft the user can otherwise not find
    /// their way back to.
    @Test("Test A Draft Meal Shows The Tab Accessory")
    func testADraftMealShowsTheTabAccessory() {
        let screen = makeScreen()

        screen.interactor.draftMeal = meal()

        #expect(screen.presenter.showTabAccessory)
        #expect(screen.presenter.draftMeal?.authorId == "user-1")
    }

    /// With neither, nothing sits above the tab bar taking up room.
    @Test("Test Nothing Running Shows No Tab Accessory")
    func testNothingRunningShowsNoTabAccessory() {
        let screen = makeScreen()

        #expect(!screen.presenter.showTabAccessory)
        #expect(screen.presenter.activeSession == nil)
    }
}
