//
//  NotificationsPresenter.swift
//  Compound
//
//  Created by Andrew Coyle on 26/10/2025.
//

import SwiftUI

@Observable
@MainActor
class NotificationsPresenter {
    private let interactor: NotificationsInteractor
    private let router: NotificationsRouter
    private let followFlow: FollowFlow

    /// Requests to follow the reader's private profile, answered from the top of the screen.
    var incomingFollowRequests: [FollowRequestModel] {
        interactor.incomingFollowRequests
    }

    var activityNotifications: [ActivityNotificationModel] {
        interactor.activityNotifications
    }

    /// True only until the first load lands, so pull-to-refresh does not tear the list down and
    /// lose the scroll position: the refresh control is its own indicator for that case.
    private(set) var isLoading: Bool = true
    private var hasLoadedOnce = false
    private(set) var loadFailed = false

    init(
        interactor: NotificationsInteractor,
        router: NotificationsRouter
    ) {
        self.interactor = interactor
        self.router = router
        self.followFlow = FollowFlow(interactor: interactor, router: router)
    }
    
    func onViewAppear() {
        interactor.trackScreenEvent(event: Event.onAppear)
    }
    
    func onViewDisappear() {
        interactor.trackEvent(event: Event.onDisappear)
    }

    func loadNotifications() async {
        isLoading = !hasLoadedOnce
        do {
            try await interactor.fetchActivityNotifications()
            loadFailed = false
        } catch {
            // Only surfaced as an empty-inbox misread before this: a real failure and "no
            // notifications yet" read identically to the person looking at the screen.
            interactor.trackEvent(event: Event.loadNotificationsFail(error: error))
            loadFailed = true
        }
        interactor.clearAllDeliveredNotifications()
        isLoading = false
        hasLoadedOnce = true
    }

    /// What is new stays new until it is opened or this says it was read, so it can be told from the rest.
    func onMarkReadPressed() {
        interactor.trackEvent(event: Event.markReadPressed)
        interactor.playHaptic(option: .success)
        Task {
            // Silent: a stale unread badge is the right fallback for this one, not an alert.
            do {
                try await interactor.markActivityNotificationsRead()
            } catch {
                interactor.trackEvent(event: Event.markReadFail(error: error))
            }
        }
    }

    func onRetryLoadPressed() {
        Task { await loadNotifications() }
    }

    /// Pull-to-refresh re-reads the follow requests too, in case the listener has dropped. The
    /// refresh control is the indicator here, so this never sets `isLoading` and tears the list down.
    func onPullToRefresh() async {
        // Silent: the live listener still owns this list; the refresh is only a backstop.
        do {
            try await interactor.fetchIncomingFollowRequests()
        } catch {
            interactor.trackEvent(event: Event.loadFollowRequestsFail(error: error))
        }
        await loadNotifications()
    }

    func onNotificationDeleted(_ notification: ActivityNotificationModel) {
        interactor.trackEvent(event: Event.deleteNotificationStart)
        Task {
            do {
                try await interactor.deleteActivityNotification(id: notification.id)
                interactor.trackEvent(event: Event.deleteNotificationSuccess)
            } catch {
                interactor.trackEvent(event: Event.deleteNotificationFail(error: error))
                router.showSimpleAlert(title: String(localized: "Unable to Delete Notification"), subtitle: String(localized: "Please try again."))
            }
        }
    }

    // MARK: Follow back and follow requests

    /// Only a follow row offers a follow back, and never for the reader themselves.
    func showsFollowBack(for notification: ActivityNotificationModel) -> Bool {
        notification.type == .follow && notification.actorId != interactor.currentUser?.userId
    }

    func followBackState(for notification: ActivityNotificationModel) -> FollowState {
        interactor.followState(for: notification.actorId)
    }

    /// The notification does not carry the actor's privacy, so the profile is read when the button
    /// is tapped: whether it follows or requests depends on the account as it is now, not as it was
    /// when they followed.
    func onFollowBackPressed(_ notification: ActivityNotificationModel) {
        interactor.trackEvent(event: Event.followBackPressed)
        Task {
            do {
                let actor = try await interactor.getUser(userId: notification.actorId)
                followFlow.onButtonPressed(user: actor)
            } catch {
                interactor.trackEvent(event: Event.followBackFail(error: error))
                router.showSimpleAlert(title: String(localized: "Unable to Follow User"), subtitle: String(localized: "Please try again."))
            }
        }
    }

    func onAcceptRequestPressed(_ request: FollowRequestModel) {
        respond(to: request, accept: true)
    }

    func onDeclineRequestPressed(_ request: FollowRequestModel) {
        respond(to: request, accept: false)
    }

    private func respond(to request: FollowRequestModel, accept: Bool) {
        interactor.trackEvent(event: Event.followRequestAnswered(accept: accept))
        interactor.trackEvent(event: Event.respondStart(accept: accept))
        Task {
            do {
                try await interactor.respondToFollowRequest(requesterId: request.requesterId, accept: accept)
                interactor.trackEvent(event: Event.respondSuccess(accept: accept))
                if accept { interactor.playHaptic(option: .success) }
            } catch {
                interactor.trackEvent(event: Event.respondFail(error: error))
                interactor.playHaptic(option: .error)
                router.showSimpleAlert(title: String(localized: "Unable to Answer Request"), subtitle: String(localized: "Please try again."))
            }
        }
    }

    func onDismissPressed() {
        router.dismissScreen()
    }

    /// The row being opened, so its own button can show a spinner instead of the whole screen going
    /// behind a loading modal for what is just a read.
    private(set) var loadingNotificationId: String?

    /// Somebody already in it goes to the group itself, on Social under this sheet.
    private func openGroup(id: String) async throws {
        let group = try await interactor.fetchGroup(id: id)
        if let readerId = interactor.currentUser?.userId, group.memberIds.contains(readerId) {
            router.dismissScreen()
            DeepLink.group(id: id).post()
        } else {
            router.showGroupInvitationView(delegate: GroupInvitationDelegate(group: group))
        }
    }

    /// A like, comment or mention opens the session it is about — a comment or mention with its
    /// thread on top — a follow, an accepted request or a nudge opens the other person's profile, and
    /// a share opens the shared template or mesocycle, and a challenge opens its standings,
    /// or the question whether to join it, as a group does.
    func onNotificationPressed(_ notification: ActivityNotificationModel) {
        interactor.trackEvent(event: Event.notificationPressed(type: notification.type))
        loadingNotificationId = notification.id
        Task {
            defer { loadingNotificationId = nil }
            do {
                switch notification.type {
                case .follow, .followAccepted, .nudge:
                    let user = try await interactor.getUser(userId: notification.actorId)
                    router.showSocialProfileView(delegate: SocialProfileDelegate(user: user))
                case .like, .comment, .mention:
                    // Browsing pushes: everything opened from inside the Notifications sheet
                    // pushes within it rather than sheeting on top.
                    let session = try await interactor.fetchWorkoutSession(id: notification.sessionId, authorId: notification.sessionAuthorId)
                    let delegate = WorkoutSessionDetailDelegate(workoutSession: session)
                    if notification.type == .like {
                        router.showWorkoutSessionDetailView(delegate: delegate)
                    } else {
                        router.showWorkoutSessionThreadPushed(delegate: delegate)
                    }
                case .share:
                    let share = try await interactor.fetchShare(id: notification.shareId ?? "")
                    router.showSharedItemView(delegate: SharedItemDelegate(share: share, senderName: notification.actorDisplayName, isPushed: true))
                case .challengeComplete, .challengeAdded, .challengeInvited:
                    let challenge = try await interactor.fetchChallenge(id: notification.challengeId ?? "")
                    router.showChallengeDetailView(delegate: ChallengeDetailDelegate(challenge: challenge))
                case .groupInvited:
                    try await openGroup(id: notification.groupId ?? "")
                }
            } catch {
                interactor.trackEvent(event: Event.openNotificationFail(type: notification.type, error: error))
                if Self.isGone(error), await showGone(notification) { return }
                router.showSimpleAlert(title: String(localized: "Unable to Open"), subtitle: String(localized: "It may have been deleted. Please try again."))
            }
        }
    }
    
    /// The server answered that it isn't there, or that the reader may no longer see it.
    private static func isGone(_ error: Error) -> Bool {
        if case DecodingError.valueNotFound = error { return true }
        if (error as? URLError)?.code == .fileDoesNotExist { return true }
        // Firestore's codes for not found and permission denied.
        let error = error as NSError
        return error.domain == "FIRFirestoreErrorDomain" && [5, 7].contains(error.code)
    }

    /// Whether there was a page to show: only a workout or something shared can be taken back.
    private func showGone(_ notification: ActivityNotificationModel) async -> Bool {
        // With no signal nothing is found, which says nothing about whether it is still there.
        guard !interactor.isOffline else { return false }
        let ownerId: String
        switch notification.type {
        case .like, .comment, .mention: ownerId = notification.sessionAuthorId
        case .share: ownerId = notification.actorId
        case .follow, .followAccepted, .nudge, .challengeComplete, .challengeAdded, .challengeInvited, .groupInvited: return false
        }
        guard ownerId != interactor.currentUser?.userId else {
            router.showGoneView(delegate: GoneDelegate())
            return true
        }
        guard let owner = try? await interactor.getUser(userId: ownerId) else { return false }
        router.showGoneView(delegate: GoneDelegate(owner: owner, isPlan: notification.type == .share, onSeeOthers: { [weak self] in
            self?.router.showSocialProfileView(delegate: SocialProfileDelegate(user: owner))
        }))
        return true
    }

    func onNotificationSettingsPressed() {
        router.showNotificationSettingsView(delegate: NotificationSettingsDelegate())
    }
}

extension NotificationsPresenter {
    enum Event: LoggableEvent {
        case onAppear
        case onDisappear
        case notificationPressed(type: ActivityNotificationModel.ActivityType)
        case followBackPressed
        case followRequestAnswered(accept: Bool)
        case deleteNotificationStart
        case deleteNotificationSuccess
        case deleteNotificationFail(error: Error)
        case loadNotificationsFail(error: Error)
        case markReadPressed
        case markReadFail(error: Error)
        case loadFollowRequestsFail(error: Error)
        case followBackFail(error: Error)
        case respondStart(accept: Bool)
        case respondSuccess(accept: Bool)
        case respondFail(error: Error)
        case openNotificationFail(type: ActivityNotificationModel.ActivityType, error: Error)
        case loadMoreFail(error: Error)

        var eventName: String {
            switch self {
            case .deleteNotificationStart: return "NotificationsView_DeleteNotification_Start"
            case .deleteNotificationSuccess: return "NotificationsView_DeleteNotification_Success"
            case .deleteNotificationFail: return "NotificationsView_DeleteNotification_Fail"
            case .loadNotificationsFail: return "NotificationsView_LoadNotifications_Fail"
            case .markReadPressed: return "NotificationsView_MarkRead_Press"
            case .markReadFail: return "NotificationsView_MarkRead_Fail"
            case .loadFollowRequestsFail: return "NotificationsView_LoadFollowRequests_Fail"
            case .followBackFail: return "NotificationsView_FollowBack_Fail"
            case .respondStart: return "NotificationsView_RespondToFollowRequest_Start"
            case .respondSuccess: return "NotificationsView_RespondToFollowRequest_Success"
            case .respondFail: return "NotificationsView_RespondToFollowRequest_Fail"
            case .openNotificationFail: return "NotificationsView_OpenNotification_Fail"
            case .loadMoreFail: return "NotificationsView_LoadMore_Fail"
            case .onAppear:     return "NotificationsView_Appear"
            case .onDisappear:  return "NotificationsView_Disappear"
            case .notificationPressed: return "NotificationsView_Notification_Pressed"
            case .followBackPressed: return "NotificationsView_FollowBack_Pressed"
            case .followRequestAnswered: return "NotificationsView_FollowRequest_Answered"
            }
        }
        
        var parameters: [String: Any]? {
            switch self {
            case .deleteNotificationFail(error: let error), .loadNotificationsFail(error: let error),
                 .markReadFail(error: let error), .loadFollowRequestsFail(error: let error),
                 .followBackFail(error: let error), .respondFail(error: let error), .loadMoreFail(error: let error):
                return error.eventParameters
            case .openNotificationFail(let type, let error):
                return error.eventParameters.merging(["type": type.rawValue]) { current, _ in current }
            case .notificationPressed(let type):
                return ["type": type.rawValue]
            case .followRequestAnswered(let accept), .respondStart(let accept), .respondSuccess(let accept):
                return ["accept": accept]
            default:
                return nil
            }
        }
        
        var type: LogType {
            switch self {
            case .deleteNotificationFail, .loadNotificationsFail, .followBackFail, .respondFail, .openNotificationFail, .loadMoreFail:
                return .severe
            case .markReadFail, .loadFollowRequestsFail:
                return .warning
            default:
                return .analytic
                
            }
        }
    }
}

// MARK: - GroupedNotifications

extension NotificationsPresenter {
    var notificationGroups: [NotificationGroup] {
        NotificationGrouping.group(activityNotifications)
    }

    var newGroups: [NotificationGroup] { notificationGroups.filter { !$0.isRead } }
    var earlierGroups: [NotificationGroup] { notificationGroups.filter(\.isRead) }

    var canLoadMore: Bool {
        interactor.canLoadMoreActivityNotifications
    }

    /// Marks every member read and opens what the group is about. Members share a type and a
    /// session, so the newest one stands for all of them.
    func onGroupPressed(_ group: NotificationGroup) {
        let unreadIds = group.unreadIds
        if !unreadIds.isEmpty {
            // Silent: a row left looking unread is the fallback, not an alert over the tap-through.
            Task {
                do {
                    try await interactor.markActivityNotificationsRead(ids: unreadIds)
                } catch {
                    interactor.trackEvent(event: Event.markReadFail(error: error))
                }
            }
        }
        onNotificationPressed(group.newest)
    }

    /// Swiping a group away removes every notification in it.
    func onGroupDeleted(_ group: NotificationGroup) {
        group.members.forEach(onNotificationDeleted)
    }

    func onLoadMorePressed() {
        interactor.trackEvent(event: GroupedNotificationsEvent.loadMore)
        Task {
            do {
                try await interactor.fetchMoreActivityNotifications()
            } catch {
                interactor.trackEvent(event: Event.loadMoreFail(error: error))
                router.showAlert(title: String(localized: "Unable to Load More"), error: error)
            }
        }
    }

    enum GroupedNotificationsEvent: LoggableEvent {
        case loadMore

        var eventName: String { "NotificationsView_LoadMore_Pressed" }
        var parameters: [String: Any]? { nil }
        var type: LogType { .analytic }
    }
}
